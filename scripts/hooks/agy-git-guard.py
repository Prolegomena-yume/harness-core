#!/usr/bin/env python3
"""Antigravity (AGY) lifecycle hook: git commit boundary & worktree clean guard.

要件(役員 人見 2026-12-29):
1. PreToolUse (run_command):
   - 素の git による commit / merge / pull / revert / cherry-pick / rebase / am /
     annotated tag を弾き、git-as <役> を強制する(既存 git-commit-guard.sh と同等)。
   - 本セッションで触っていないファイルが含まれる commit を弾く(巻き添え防止)。
   - 抜け道: `git-as --force <役> commit ...` / `git-as --allow-untouched <役> commit ...`
     または環境変数 `HARNESS_ALLOW_UNTOUCHED=1` で未編集ファイル混入チェックのみ解除
     (worktree 整理の明示指示用。役名強制は維持)。
2. PostToolUse / PreToolUse / PreInvocation / SessionStart:
   - 各リポごとに「本セッションで自コンテクストが編集・作成したファイル(session_touched)」と
     「このターンで自コンテクストが編集・作成したファイル(turn_touched)」を追跡する。
   - 追跡対象は自コンテクストの書き込み系ツール(write_file / edit_file 等)の引数パス、
     および run_command 内の明示的なファイル書き込み操作(出力リダイレクト・cp/mv/rm/touch/tee/git rm/git mv 等)のみ。
   - ツール実行前後の `git status` 全リポスナップショット差分は使わない
     (並行稼働中の別セッションが書き出したファイルを誤検知・巻き込みしないため。役員 人見 2026-12-29 指示)。
   - 単なる `git add` による staging は「編集」に含めない。
3. Stop:
   - このターンで触ったファイルのうち未コミットが残っていれば
     `{"decision": "continue", "reason": "..."}` を返し、確認を求めず対象ファイルだけ
     名指しで stage + `git-as <役> commit` させる。
   - 無限ループ防止のため連続続行は上限 2 回まで。中断・エラー・マージ途中は素通し。

出力は AGY hooks.json の strict protojson 契約に従い常に exit 0 で返す。
"""

import fcntl
import hashlib
import json
import os
import re
import subprocess
import sys
import time

# 読み取り専用・非ファイル操作ツール(スナップショット比較を省略して高速化)
READONLY_TOOLS = {
    "read_file",
    "view_file",
    "view_file_outline",
    "view_code_item",
    "list_dir",
    "find_by_name",
    "grep_search",
    "search_web",
    "read_url_content",
    "ask_question",
    "update_steps",
    "send_message",
    "manage_task",
    "manage_subagents",
    "schedule",
    "define_subagent",
    "list_resources",
    "read_resource",
}

# 直接ファイルパス引数を持つ書き込み系ツール名
WRITE_TOOLS = {
    "write_file",
    "edit_file",
    "write_to_file",
    "replace_file_content",
    "multi_replace_file_content",
    "delete_file",
    "move_file",
    "apply_patch",
}

PATH_ARG_KEYS = (
    "Path",
    "TargetFile",
    "FilePath",
    "path",
    "file_path",
    "target_file",
    "SourcePath",
    "DestPath",
    "Destination",
)

MAX_STOP_RETRIES = 2
HASH_SIZE_LIMIT = 1024 * 1024  # 1MB 超は (size, mode, mtime_ns) で比較
GIT_TIMEOUT = 5


# ---- git / filesystem helpers ----

def run_git(repo_dir, args, timeout=GIT_TIMEOUT):
    env = dict(os.environ, GIT_OPTIONAL_LOCKS="0")
    try:
        r = subprocess.run(
            ["git", "-c", "core.quotePath=false"] + args,
            cwd=repo_dir,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=timeout,
            env=env,
        )
    except Exception:
        return None
    if r.returncode != 0:
        return None
    return r.stdout


def find_repo_root(path):
    """path(ファイルまたはディレクトリ)が属する git リポの toplevel を返す。"""
    if not path:
        return None
    p = os.path.expanduser(str(path))
    if not os.path.isabs(p):
        return None
    cur = p
    # 存在しない新規ファイルの場合は親へ遡る
    while cur and not os.path.isdir(cur):
        parent = os.path.dirname(cur)
        if parent == cur:
            return None
        cur = parent
    if not cur:
        return None
    out = run_git(cur, ["rev-parse", "--show-toplevel"])
    if not out:
        return None
    top = out.decode("utf-8", errors="replace").strip()
    return os.path.realpath(top) if top and os.path.isdir(top) else None


def repo_git_dir(repo_root):
    out = run_git(repo_root, ["rev-parse", "--path-format=absolute", "--git-dir"])
    if not out:
        return None
    return out.decode("utf-8", errors="replace").strip()


def is_merge_or_rebase_in_progress(repo_root):
    gdir = repo_git_dir(repo_root)
    if not gdir:
        return False
    markers = (
        "MERGE_HEAD",
        "REBASE_HEAD",
        "CHERRY_PICK_HEAD",
        "REVERT_HEAD",
        "BISECT_LOG",
        "rebase-merge",
        "rebase-apply",
    )
    return any(os.path.exists(os.path.join(gdir, m)) for m in markers)


def parse_porcelain_z(raw):
    """`git status --porcelain=v1 -z -uall` の出力を {path: xy} に展開する。"""
    result = {}
    if not raw:
        return result
    parts = raw.split(b"\0")
    i = 0
    n = len(parts)
    while i < n:
        entry = parts[i]
        i += 1
        if not entry or len(entry) < 4:
            continue
        xy = entry[:2].decode("ascii", errors="replace")
        path = entry[3:].decode("utf-8", errors="surrogateescape")
        # Rename / Copy は直後に旧パスが 1 フィールド続く
        if xy[0] in ("R", "C") or xy[1] in ("R", "C"):
            if i < n:
                old_path = parts[i].decode("utf-8", errors="surrogateescape")
                i += 1
                result[old_path] = xy
        result[path] = xy
    return result


def get_status_map(repo_root):
    raw = run_git(repo_root, ["status", "--porcelain=v1", "-z", "-uall"])
    if raw is None:
        return {}
    return parse_porcelain_z(raw)


def get_staged_files(repo_root):
    raw = run_git(repo_root, ["diff", "--cached", "--name-only", "-z"])
    if not raw:
        return set()
    return {
        p.decode("utf-8", errors="surrogateescape")
        for p in raw.split(b"\0")
        if p
    }


def get_tracked_unstaged_files(repo_root):
    raw = run_git(repo_root, ["diff", "--name-only", "-z"])
    if not raw:
        return set()
    return {
        p.decode("utf-8", errors="surrogateescape")
        for p in raw.split(b"\0")
        if p
    }


def worktree_fingerprint(repo_root, rel_path):
    """worktree 上の 1 パスの内容指紋を返す(staging の有無には依存しない)。
    lstat(size / exec_bits / mtime_ns / ino)を使うため大量の未追跡があっても高速。
    `git add` は read-only のため mtime_ns / size / mode / ino は一切変化しない。
    """
    full = os.path.join(repo_root, rel_path)
    try:
        st = os.lstat(full)
    except OSError:
        return "MISSING"
    mode = st.st_mode
    if os.path.islink(full):
        try:
            target = os.readlink(full)
        except OSError:
            target = ""
        return "L:" + hashlib.sha256(target.encode("utf-8", errors="surrogateescape")).hexdigest()[:16]
    if os.path.isdir(full):
        if os.path.exists(os.path.join(full, ".git")):
            sub_head = run_git(full, ["rev-parse", "HEAD"])
            if sub_head:
                return "S:" + sub_head.decode("utf-8", errors="replace").strip()[:16]
        return "D:%d" % st.st_mtime_ns
    return "F:%d:%o:%d:%d" % (st.st_size, mode & 0o111, st.st_mtime_ns, st.st_ino)


def snapshot_repo(repo_root):
    """dirty パスごとの {path: [xy, worktree_fingerprint]} を返す。"""
    smap = get_status_map(repo_root)
    snap = {}
    for p, xy in smap.items():
        snap[p] = [xy, worktree_fingerprint(repo_root, p)]
    return snap


def diff_snapshots(before, after):
    """before -> after で worktree 内容が変化したパス集合を返す。
    単なる `git add`(xy の index 側だけ変化し worktree_fingerprint が同一)は含めない。
    """
    changed = set()
    for p, a_val in after.items():
        b_val = before.get(p)
        if b_val is None:
            # clean だった tracked ファイルが編集/削除された、または新規 untracked が出現
            changed.add(p)
        else:
            b_xy, b_fp = b_val
            a_xy, a_fp = a_val
            if a_fp != b_fp:
                changed.add(p)
            elif b_xy[0] != "D" and a_xy[0] == "D" and a_fp == "MISSING":
                changed.add(p)
    return changed


# ---- State persistence with flock ----

def safe_id(s):
    return re.sub(r"[^A-Za-z0-9._-]", "_", str(s or "default"))[:120]


def state_paths(payload):
    conv_id = safe_id(payload.get("conversationId") or "default")
    art = payload.get("artifactDirectoryPath") or ""
    if art and os.path.isabs(art):
        base = os.path.join(art, "scratch")
    else:
        base = os.path.join(os.path.expanduser("~"), ".cache", "harness-agy-git-guard")
    os.makedirs(base, exist_ok=True)
    return (
        os.path.join(base, "state-" + conv_id + ".json"),
        os.path.join(base, "state-" + conv_id + ".lock"),
    )


def default_state():
    return {
        "v": 1,
        "repos": [],
        "session_touched": {},
        "turn_touched": {},
        "pre_snapshots": {},
        "stop_retries": 0,
    }


class LockedState:
    def __init__(self, payload):
        self.path, self.lock_path = state_paths(payload)
        self.lock_f = None
        self.data = None

    def __enter__(self):
        self.lock_f = open(self.lock_path, "a+")
        t0 = time.time()
        while True:
            try:
                fcntl.flock(self.lock_f.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except OSError:
                if time.time() - t0 > 3.0:
                    break
                time.sleep(0.01)
        try:
            with open(self.path, "r", encoding="utf-8") as f:
                loaded = json.load(f)
            if isinstance(loaded, dict) and loaded.get("v") == 1:
                self.data = loaded
            else:
                self.data = default_state()
        except Exception:
            self.data = default_state()
        return self.data

    def save(self):
        tmp = "%s.%d.tmp" % (self.path, os.getpid())
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(self.data, f, ensure_ascii=False)
        os.replace(tmp, self.path)

    def __exit__(self, exc_type, exc, tb):
        try:
            if exc_type is None and self.data is not None:
                self.save()
        finally:
            if self.lock_f is not None:
                try:
                    fcntl.flock(self.lock_f.fileno(), fcntl.LOCK_UN)
                except Exception:
                    pass
                try:
                    self.lock_f.close()
                except Exception:
                    pass


def ensure_repo(state, repo_root):
    if not repo_root:
        return
    if repo_root not in state["repos"]:
        state["repos"].append(repo_root)
    state["session_touched"].setdefault(repo_root, [])
    state["turn_touched"].setdefault(repo_root, [])


def normalize_rel_path(p):
    """リポ相対パスを正規化する。先頭の `./` だけを落とし、`.claude/...` のドットは保持する。"""
    norm = str(p).replace("\\", "/")
    while norm.startswith("./"):
        norm = norm[2:]
    norm = norm.lstrip("/").rstrip("/")
    return "" if norm == "." else norm


def mark_touched(state, repo_root, rel_paths):
    if not repo_root or not rel_paths:
        return
    ensure_repo(state, repo_root)
    st_set = set(state["session_touched"][repo_root])
    tt_set = set(state["turn_touched"][repo_root])
    for p in rel_paths:
        norm = normalize_rel_path(p)
        if not norm:
            continue
        st_set.add(norm)
        tt_set.add(norm)
    state["session_touched"][repo_root] = sorted(st_set)
    state["turn_touched"][repo_root] = sorted(tt_set)


def discover_repos_from_payload(payload, tool_args=None):
    repos = []
    seen = set()

    def add_path(p):
        r = find_repo_root(p)
        if r and r not in seen:
            seen.add(r)
            repos.append(r)

    cwd = payload.get("cwd")
    if isinstance(cwd, str) and cwd:
        add_path(cwd)
    for wp in payload.get("workspacePaths") or []:
        if isinstance(wp, str) and wp:
            add_path(wp)
    if isinstance(tool_args, dict):
        for k in PATH_ARG_KEYS:
            v = tool_args.get(k)
            if isinstance(v, str) and v:
                p = v
                if not os.path.isabs(p) and isinstance(cwd, str) and cwd:
                    p = os.path.join(cwd, p)
                add_path(p)
        cmd = tool_args.get("CommandLine") or tool_args.get("command") or ""
        if isinstance(cmd, str) and cmd:
            # コマンド内の絶対パス・~/パスから対象リポを拾う
            for m in re.finditer(r"(?:~|(?<![A-Za-z0-9._-])/)[A-Za-z0-9._/+-]+", cmd):
                cand = os.path.expanduser(m.group(0))
                if os.path.exists(cand) or os.path.exists(os.path.dirname(cand)):
                    add_path(cand)
    return repos


# ---- Shell command parser (git-commit-guard.sh と同等の厳密パーサ) ----

COMMIT_SUBS = "commit|commit-tree|merge|pull|revert|cherry-pick|rebase|am|tag"
LOOSE_PLAIN_GIT = re.compile(
    r"(?<![\w-])git(?![\w-])(?:\s+\S+){0,8}?\s+(?:%s)(?![\w-])" % COMMIT_SUBS
)
MAX_DEPTH = 5


class ParseError(Exception):
    pass


class Scanner:
    """シェル文字列をクォート・heredoc・コマンド置換を尊重してセグメントに割る。"""

    def __init__(self, s):
        self.s = s
        self.segs = []  # [(words, raw)]
        self.redir_outs = []  # [(seg_index, target_word)]

    def dquote(self, i, cur):
        s, n = self.s, len(self.s)
        while i < n:
            c = s[i]
            if c == '"':
                return i + 1
            if c == "\\" and i + 1 < n:
                if s[i + 1] == "\n":
                    i += 2
                elif s[i + 1] in '$`"\\':
                    cur.append(s[i + 1])
                    i += 2
                else:
                    cur.append(c)
                    i += 1
                continue
            if c == "$" and s.startswith("$(", i):
                i = self.run(i + 2, nested=True)
                cur.append("SUBST")
                continue
            if c == "`":
                i = self.backtick(i)
                cur.append("SUBST")
                continue
            cur.append(c)
            i += 1
        raise ParseError("unterminated double quote")

    def backtick(self, i):
        s, n = self.s, len(self.s)
        j = i + 1
        while j < n and s[j] != "`":
            j += 2 if s[j] == "\\" else 1
        if j >= n:
            raise ParseError("unterminated backtick")
        sub = Scanner(s[i + 1:j].replace("\\`", "`"))
        sub.run(0)
        base_idx = len(self.segs)
        self.segs.extend(sub.segs)
        for si, tgt in sub.redir_outs:
            self.redir_outs.append((base_idx + si, tgt))
        return j + 1

    def run(self, i, nested=False):
        s, n = self.s, len(self.s)
        words = []
        cur = []
        st = {"inword": False, "redir": False, "redir_out": False, "start": i}
        heredocs = []
        depth = 0

        def flush_word():
            if st["inword"]:
                w = "".join(cur)
                if st["redir"]:
                    if st["redir_out"]:
                        self.redir_outs.append((len(self.segs), w))
                    st["redir"] = False
                    st["redir_out"] = False
                else:
                    words.append(w)
            cur.clear()
            st["inword"] = False

        def flush_seg(end):
            flush_word()
            st["redir"] = False
            st["redir_out"] = False
            if words:
                self.segs.append((list(words), s[st["start"]:end].strip()))
                words.clear()

        def redirect_prefix():
            if st["inword"] and "".join(cur).isdigit():
                cur.clear()
                st["inword"] = False
            else:
                flush_word()

        while i < n:
            c = s[i]
            if c == "\\":
                if i + 1 < n and s[i + 1] == "\n":
                    i += 2
                elif i + 1 < n:
                    cur.append(s[i + 1])
                    st["inword"] = True
                    i += 2
                else:
                    i += 1
                continue
            if c == "'":
                j = s.find("'", i + 1)
                if j < 0:
                    raise ParseError("unterminated single quote")
                cur.append(s[i + 1:j])
                st["inword"] = True
                i = j + 1
                continue
            if c == '"':
                i = self.dquote(i + 1, cur)
                st["inword"] = True
                continue
            if c == "$" and s.startswith("$'", i):
                j = i + 2
                while j < n and s[j] != "'":
                    j += 2 if s[j] == "\\" else 1
                if j >= n:
                    raise ParseError("unterminated $'")
                cur.append(s[i + 2:j])
                st["inword"] = True
                i = j + 1
                continue
            if c == "$" and s.startswith("$(", i):
                i = self.run(i + 2, nested=True)
                cur.append("SUBST")
                st["inword"] = True
                continue
            if c == "`":
                i = self.backtick(i)
                cur.append("SUBST")
                st["inword"] = True
                continue
            if c in " \t":
                flush_word()
                i += 1
                continue
            if c == "#" and not st["inword"]:
                j = s.find("\n", i)
                i = n if j < 0 else j
                continue
            if c == "\n":
                flush_seg(i)
                i += 1
                for delim, strip in heredocs:
                    while i < n:
                        j = s.find("\n", i)
                        line = s[i:] if j < 0 else s[i:j]
                        i = n if j < 0 else j + 1
                        if (line.lstrip("\t") if strip else line) == delim:
                            break
                heredocs = []
                st["start"] = i
                continue
            if c == "<" and s.startswith("<<", i) and not s.startswith("<<<", i):
                redirect_prefix()
                j = i + 2
                strip = False
                if j < n and s[j] == "-":
                    strip = True
                    j += 1
                while j < n and s[j] in " \t":
                    j += 1
                delim = []
                while j < n and s[j] not in " \t\n;&|()<>":
                    ch = s[j]
                    if ch in "'\"":
                        k = s.find(ch, j + 1)
                        if k < 0:
                            raise ParseError("unterminated heredoc delimiter")
                        delim.append(s[j + 1:k])
                        j = k + 1
                    elif ch == "\\" and j + 1 < n:
                        delim.append(s[j + 1])
                        j += 2
                    else:
                        delim.append(ch)
                        j += 1
                heredocs.append(("".join(delim), strip))
                i = j
                continue
            if c in "<>" and i + 1 < n and s[i + 1] == "(":
                i = self.run(i + 2, nested=True)
                cur.append("SUBST")
                st["inword"] = True
                continue
            if c in "<>" or (c == "&" and s.startswith("&>", i)):
                redirect_prefix()
                m = re.compile(r"&>>|&>|>>|>&|<&|>\||<>|>|<").match(s, i)
                op = m.group(0)
                i = m.end()
                st["redir"] = True
                st["redir_out"] = op in (">", ">>", ">|", "&>", "&>>", "<>")
                continue
            if c in ";|&()":
                flush_seg(i)
                if c == ";":
                    i += 1
                elif c == "|":
                    i += 2 if s.startswith(("||", "|&"), i) else 1
                elif c == "&":
                    i += 2 if s.startswith("&&", i) else 1
                elif c == "(":
                    depth += 1
                    i += 1
                else:
                    i += 1
                    if depth > 0:
                        depth -= 1
                    elif nested:
                        return i
                st["start"] = i
                continue
            cur.append(c)
            st["inword"] = True
            i += 1
        flush_seg(n)
        if nested:
            raise ParseError("unterminated command substitution")
        return n


ENV_ASSIGN = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*)=(.*)$")
RESERVED = {"{", "}", "!", "if", "then", "else", "elif", "do", "while", "until"}
WRAPPERS = {
    "env": {"-u", "-C", "-S", "--unset", "--chdir"},
    "command": set(),
    "builtin": set(),
    "exec": {"-a"},
    "nohup": set(),
    "setsid": set(),
    "time": {"-f", "-o", "--format", "--output"},
    "nice": {"-n", "--adjustment"},
    "timeout": {"-s", "-k", "--signal", "--kill-after"},
    "xargs": {"-I", "-n", "-L", "-P", "-d", "-s", "-E", "-a"},
    "sudo": {
        "-u", "-g", "-h", "-p", "-C", "-D", "-R", "-T", "-U", "-r", "-t",
        "--user", "--group", "--host", "--prompt", "--chdir",
    },
}
SHELLS = {"bash", "sh", "zsh", "dash", "ksh"}
GIT_VALUE_FLAGS = {
    "-C", "-c", "--git-dir", "--work-tree", "--namespace",
    "--config-env", "--super-prefix",
}
NO_COMMIT_CLUSTER = re.compile(r"^-[nxes]*n[nxes]*$")


def strip_prefix_with_env(words):
    """先頭の VAR=val・予約語・ラッパーを剥ぎ、(残りの単語列, env dict) を返す。"""
    w = list(words)
    envs = {}
    while w:
        h = w[0]
        m = ENV_ASSIGN.match(h)
        if m:
            envs[m.group(1)] = m.group(2)
            w = w[1:]
            continue
        if h in RESERVED:
            w = w[1:]
            continue
        b = os.path.basename(h)
        if b in WRAPPERS:
            vflags = WRAPPERS[b]
            w = w[1:]
            while w:
                a = w[0]
                if a == "--":
                    w = w[1:]
                    break
                if a in vflags:
                    w = w[2:]
                elif ENV_ASSIGN.match(a):
                    m2 = ENV_ASSIGN.match(a)
                    envs[m2.group(1)] = m2.group(2)
                    w = w[1:]
                elif a.startswith("-") and a != "-":
                    w = w[1:]
                else:
                    break
            if b == "timeout" and w:
                w = w[1:]
            continue
        break
    return w, envs


def split_git_with_c(args):
    """git グローバルフラグを飛ばして (サブコマンド, 残り引数, -C ディレクトリリスト) を返す。"""
    i = 0
    c_dirs = []
    while i < len(args):
        a = args[i]
        if a == "-C" and i + 1 < len(args):
            c_dirs.append(args[i + 1])
            i += 2
            continue
        if a.startswith("-C") and len(a) > 2:
            c_dirs.append(a[2:])
            i += 1
            continue
        if a in GIT_VALUE_FLAGS:
            i += 2
            continue
        if a.startswith("-"):
            i += 1
            continue
        return a, args[i + 1:], c_dirs
    return None, [], c_dirs


def iter_options(args, value_flags):
    i = 0
    while i < len(args):
        a = args[i]
        if a == "--":
            return
        if a in value_flags:
            i += 2
            continue
        yield a
        i += 1


def tag_makes_annotated(args):
    long_names = ("annotate", "sign", "local-user", "message", "file")
    value_long = {
        "--sort", "--contains", "--no-contains", "--merged", "--no-merged",
        "--points-at", "--format", "--column",
    }
    i = 0
    while i < len(args):
        a = args[i]
        if a == "--":
            return False
        if a.startswith("--"):
            name = a[2:].split("=", 1)[0]
            if len(name) >= 2 and any(l.startswith(name) for l in long_names):
                return True
            if "=" not in a and a in value_long:
                i += 1
        elif a.startswith("-") and len(a) > 1:
            if any(ch in "asumF" for ch in a[1:]):
                return True
        i += 1
    return False


def blocks_plain_git(sub, args):
    def has(allow, vflags=()):
        return any(o in allow for o in iter_options(args, set(vflags)))

    if sub in ("commit", "commit-tree"):
        return True
    if sub == "merge":
        return not has(
            {"--ff-only", "--abort", "--quit", "--no-commit", "--squash"},
            {"-m", "-F", "-s", "-X", "--message", "--file", "--strategy",
             "--strategy-option", "--into-name"},
        )
    if sub == "pull":
        return not has(
            {"--ff-only"},
            {"-s", "-X", "--strategy", "--strategy-option", "--upload-pack"},
        )
    if sub in ("revert", "cherry-pick"):
        vf = {"-m", "--mainline", "-X", "--strategy-option", "--strategy"}
        allow = {"--abort", "--quit", "-n", "--no-commit"}
        return not (
            has(allow, vf)
            or any(NO_COMMIT_CLUSTER.match(o) for o in iter_options(args, vf))
        )
    if sub == "rebase":
        return not has(
            {"--abort", "--quit", "--show-current-patch", "--edit-todo"},
            {"-s", "-X", "-x", "--exec", "--onto", "-C", "--strategy",
             "--strategy-option", "--whitespace"},
        )
    if sub == "am":
        return not has(
            {"--abort", "--quit", "--show-current-patch"},
            {"-p", "-C", "--directory", "--exclude", "--include",
             "--whitespace", "--patch-format"},
        )
    if sub == "tag":
        return tag_makes_annotated(args)
    return False


def check_plain_git(text, depth=0):
    """素の git で commit 系を叩いていれば該当セグメント文字列を返す。"""
    if depth > MAX_DEPTH:
        return text[:300]
    try:
        sc = Scanner(text)
        sc.run(0)
    except ParseError:
        return text[:300] if LOOSE_PLAIN_GIT.search(text) else None
    for words, raw in sc.segs:
        w, _ = strip_prefix_with_env(words)
        if not w:
            continue
        name = os.path.basename(w[0])
        if name == "git-as":
            continue
        if name in SHELLS:
            for k, a in enumerate(w[1:], 1):
                if a.startswith("-") and not a.startswith("--") and "c" in a and k + 1 < len(w):
                    v = check_plain_git(w[k + 1], depth + 1)
                    if v:
                        return raw
            continue
        if name == "eval":
            v = check_plain_git(" ".join(w[1:]), depth + 1)
            if v:
                return raw
            continue
        if name == "git":
            sub, args, _ = split_git_with_c(w[1:])
        elif name.startswith("git-"):
            sub, args = name[4:], w[1:]
        else:
            continue
        if sub is not None and blocks_plain_git(sub, args):
            return raw
    return None


# ---- Commit boundary check (session_touched enforcement) ----

def resolve_dir(base_dir, target):
    t = os.path.expanduser(target)
    if os.path.isabs(t):
        return os.path.normpath(t)
    return os.path.normpath(os.path.join(base_dir, t))


def to_repo_rel(repo_root, cur_dir, pathspec):
    """pathspec を repo_root 相対パスへ正規化。リポ外なら None。"""
    if not pathspec:
        return None
    full = resolve_dir(cur_dir, pathspec)
    try:
        real_repo = os.path.realpath(repo_root)
        real_full = os.path.realpath(full) if os.path.exists(full) else os.path.normpath(full)
        rel = os.path.relpath(real_full, real_repo).replace("\\", "/")
    except ValueError:
        return None
    if rel == ".":
        return ""
    if rel.startswith("../") or rel == "..":
        return None
    return rel


def expand_pathspec_against_status(repo_root, cur_dir, spec, smap, tracked_only=False):
    """git add / commit の pathspec から対象ファイル集合を推定する。"""
    if spec in (".", "./", ":"):
        rel = to_repo_rel(repo_root, cur_dir, ".")
        prefix = (rel + "/") if rel else ""
        return {
            p for p, xy in smap.items()
            if (not prefix or p.startswith(prefix) or p == rel)
            and (not tracked_only or xy != "??")
        }
    rel = to_repo_rel(repo_root, cur_dir, spec)
    if rel is None:
        return set()
    if rel == "":
        return {p for p, xy in smap.items() if not tracked_only or xy != "??"}
    # ワイルドカードを含む場合
    if any(ch in rel for ch in "*?["):
        import fnmatch
        return {
            p for p, xy in smap.items()
            if fnmatch.fnmatch(p, rel) and (not tracked_only or xy != "??")
        }
    full = os.path.join(repo_root, rel)
    if os.path.isdir(full):
        prefix = rel.rstrip("/") + "/"
        matched = {
            p for p, xy in smap.items()
            if (p == rel.rstrip("/") or p.startswith(prefix))
            and (not tracked_only or xy != "??")
        }
        return matched
    return {rel}


def parse_git_add_args(args):
    """(is_all, is_update, pathspecs)"""
    is_all = False
    is_update = False
    paths = []
    after_dd = False
    value_flags = {"--pathspec-from-file", "--chmod"}
    i = 0
    while i < len(args):
        a = args[i]
        if after_dd:
            paths.append(a)
            i += 1
            continue
        if a == "--":
            after_dd = True
            i += 1
            continue
        if a in value_flags:
            i += 2
            continue
        if a in ("-A", "--all", "--no-ignore-removal"):
            is_all = True
            i += 1
            continue
        if a in ("-u", "--update"):
            is_update = True
            i += 1
            continue
        if a.startswith("-") and not a.startswith("--"):
            if "A" in a[1:]:
                is_all = True
            if "u" in a[1:]:
                is_update = True
            i += 1
            continue
        if a.startswith("--"):
            i += 1
            continue
        paths.append(a)
        i += 1
    return is_all, is_update, paths


def parse_git_commit_args(args):
    """(has_all, has_include, pathspecs)"""
    has_all = False
    has_include = False
    paths = []
    after_dd = False
    value_flags = {
        "-m", "--message", "-F", "--file", "-C", "--reuse-message",
        "-c", "--reedit-message", "--fixup", "--squash", "-t", "--template",
        "--author", "--date", "-S", "--gpg-sign", "--cleanup",
        "--trailer", "--pathspec-from-file", "-u", "--untracked-files",
    }
    i = 0
    while i < len(args):
        a = args[i]
        if after_dd:
            paths.append(a)
            i += 1
            continue
        if a == "--":
            after_dd = True
            i += 1
            continue
        if a in value_flags:
            i += 2
            continue
        if a in ("-a", "--all"):
            has_all = True
            i += 1
            continue
        if a in ("-i", "--include"):
            has_include = True
            i += 1
            continue
        if a.startswith("-") and not a.startswith("--"):
            flags = a[1:]
            # 値を取る短オプション(m,F,C,c,t,u)が出てきたらそこでオプション文字の走査を止める
            consumes_next = False
            for idx, ch in enumerate(flags):
                if ch == "a":
                    has_all = True
                elif ch == "i":
                    has_include = True
                elif ch in ("m", "F", "C", "c", "t", "u"):
                    if idx == len(flags) - 1:
                        consumes_next = True
                    break
            i += 2 if consumes_next else 1
            continue
        if a.startswith("--"):
            i += 1
            continue
        paths.append(a)
        i += 1
    return has_all, has_include, paths


def parse_git_reset_or_restore(sub, args):
    """(clears_all_staged, pathspecs_to_unstage)"""
    if sub == "restore":
        staged = any(a in ("-S", "--staged") or (a.startswith("-") and not a.startswith("--") and "S" in a[1:]) for a in args)
        if not staged:
            return False, []
    paths = []
    after_dd = False
    value_flags = {"-s", "--source", "--pathspec-from-file"}
    i = 0
    while i < len(args):
        a = args[i]
        if after_dd:
            paths.append(a)
            i += 1
            continue
        if a == "--":
            after_dd = True
            i += 1
            continue
        if a in value_flags:
            i += 2
            continue
        if a.startswith("-"):
            i += 1
            continue
        # reset HEAD の先頭 ref はパス扱いしない
        if sub == "reset" and not paths and a in ("HEAD", "@"):
            i += 1
            continue
        paths.append(a)
        i += 1
    if sub == "reset" and not paths:
        return True, []
    return False, paths


def extract_git_invocation(words, envs):
    """セグメントから git/git-as 実行情報を抽出する。
    returns None or dict(kind, sub, args, c_dirs, allow_untouched)
    """
    if not words:
        return None
    name = os.path.basename(words[0])
    allow_untouched = (
        envs.get("HARNESS_ALLOW_UNTOUCHED") == "1"
        or os.environ.get("HARNESS_ALLOW_UNTOUCHED") == "1"
    )
    if name == "git-as":
        rest = list(words[1:])
        if rest and rest[0] in ("--force", "--allow-untouched"):
            allow_untouched = True
            rest = rest[1:]
        if len(rest) < 2:
            return None
        # rest[0] は役名
        sub, args, c_dirs = split_git_with_c(rest[1:])
        if not sub:
            return None
        return {
            "kind": "git-as",
            "sub": sub,
            "args": args,
            "c_dirs": c_dirs,
            "allow_untouched": allow_untouched,
        }
    if name == "git":
        sub, args, c_dirs = split_git_with_c(words[1:])
        if not sub:
            return None
        return {
            "kind": "git",
            "sub": sub,
            "args": args,
            "c_dirs": c_dirs,
            "allow_untouched": allow_untouched,
        }
    return None


def check_commit_boundary(command_str, base_cwd, state, depth=0):
    """本セッションで触っていないファイルを含む commit があれば deny reason を返す。"""
    if depth > MAX_DEPTH:
        return None
    try:
        sc = Scanner(command_str)
        sc.run(0)
    except ParseError:
        return None

    cur_dir = base_cwd or os.getcwd()
    # リポごとのシミュレーション staged / 同コマンド内 touched 集合
    sim_staged = {}
    sim_touched = {}
    status_cache = {}
    exported_allow = os.environ.get("HARNESS_ALLOW_UNTOUCHED") == "1"

    def get_sim_staged(rr):
        if rr not in sim_staged:
            sim_staged[rr] = set(get_staged_files(rr))
        return sim_staged[rr]

    def get_sim_touched(rr):
        return sim_touched.setdefault(rr, set())

    def get_smap(rr):
        if rr not in status_cache:
            status_cache[rr] = get_status_map(rr)
        return status_cache[rr]

    for words, raw in sc.segs:
        w, envs = strip_prefix_with_env(words)
        if not w:
            if envs.get("HARNESS_ALLOW_UNTOUCHED") == "1":
                exported_allow = True
            continue
        cmd0 = os.path.basename(w[0])
        if cmd0 == "export":
            for a in w[1:]:
                if a == "HARNESS_ALLOW_UNTOUCHED=1":
                    exported_allow = True
            continue
        if cmd0 == "cd" and len(w) >= 2:
            if not w[1].startswith("-"):
                cur_dir = resolve_dir(cur_dir, w[1])
            continue
        if cmd0 in SHELLS:
            for k, a in enumerate(w[1:], 1):
                if a.startswith("-") and not a.startswith("--") and "c" in a and k + 1 < len(w):
                    err = check_commit_boundary(w[k + 1], cur_dir, state, depth + 1)
                    if err:
                        return err
            continue
        if cmd0 == "eval":
            err = check_commit_boundary(" ".join(w[1:]), cur_dir, state, depth + 1)
            if err:
                return err
            continue

        inv = extract_git_invocation(w, envs)
        if not inv:
            continue

        eff_dir = cur_dir
        for cd_arg in inv["c_dirs"]:
            eff_dir = resolve_dir(eff_dir, cd_arg)
        repo_root = find_repo_root(eff_dir)
        if not repo_root:
            continue

        sub = inv["sub"]
        args = inv["args"]

        if sub in ("reset", "restore"):
            clears_all, unstage_specs = parse_git_reset_or_restore(sub, args)
            st = get_sim_staged(repo_root)
            if clears_all:
                st.clear()
            else:
                smap = get_smap(repo_root)
                for sp in unstage_specs:
                    for p in expand_pathspec_against_status(repo_root, eff_dir, sp, smap):
                        st.discard(p)
            continue

        if sub in ("rm", "mv"):
            st = get_sim_staged(repo_root)
            smap = get_smap(repo_root)
            st_t = get_sim_touched(repo_root)
            after_dd = False
            for a in args:
                if not after_dd and a == "--":
                    after_dd = True
                    continue
                if not after_dd and a.startswith("-"):
                    continue
                rel = to_repo_rel(repo_root, eff_dir, a)
                if rel:
                    rel = rel.rstrip("/")
                    st.add(rel)
                    st_t.add(rel)
            continue

        if sub == "add":
            is_all, is_update, add_specs = parse_git_add_args(args)
            st = get_sim_staged(repo_root)
            smap = get_smap(repo_root)
            st_t = get_sim_touched(repo_root)
            if is_all and not add_specs:
                st.update(smap.keys())
            elif is_update and not add_specs:
                st.update(p for p, xy in smap.items() if xy != "??")
            else:
                for sp in add_specs:
                    expanded = expand_pathspec_against_status(
                        repo_root, eff_dir, sp, smap, tracked_only=is_update
                    )
                    for p in expanded:
                        p_norm = p.rstrip("/")
                        st.add(p_norm)
                        # PreToolUse 時点で未存在かつ status にも無い個別ファイルは
                        # 同一コマンド前半で新規作成されるファイルとみなす
                        if p_norm not in smap and not os.path.exists(os.path.join(repo_root, p_norm)):
                            st_t.add(p_norm)
            continue

        if sub == "commit":
            if inv["allow_untouched"] or exported_allow:
                continue
            has_all, has_include, commit_specs = parse_git_commit_args(args)
            smap = get_smap(repo_root)
            if commit_specs:
                will_commit = set(get_sim_staged(repo_root)) if has_include else set()
                for sp in commit_specs:
                    will_commit.update(
                        expand_pathspec_against_status(repo_root, eff_dir, sp, smap)
                    )
            else:
                will_commit = set(get_sim_staged(repo_root))
                if has_all:
                    will_commit.update(get_tracked_unstaged_files(repo_root))

            if not will_commit:
                continue

            touched = set(state.get("session_touched", {}).get(repo_root, [])) | get_sim_touched(repo_root)
            untouched = sorted(will_commit - touched)
            if untouched:
                shown_un = ", ".join(untouched[:10]) + (
                    " ほか %d 件" % (len(untouched) - 10) if len(untouched) > 10 else ""
                )
                shown_ok = ", ".join(sorted(touched)[:10]) if touched else "(なし)"
                if len(touched) > 10:
                    shown_ok += " ほか %d 件" % (len(touched) - 10)
                return (
                    "本セッションで触っていないファイルが commit 対象に含まれているため拒否した(巻き添え防止)。\n"
                    f"- リポ: {repo_root}\n"
                    f"- 未編集ファイル: {shown_un}\n"
                    f"- 本セッションで触ったファイル: {shown_ok}\n"
                    "対処: `git reset HEAD -- <未編集ファイル>` で外し、本セッションで触ったファイルだけを個別に名指しで `git add -- <files>` してから `git-as <役> commit` せよ(`git add -A` / `git add .` / `commit -a` 禁止)。\n"
                    "※ユーザーから既存未追跡ファイルの整理・コミットを明示指示された場合のみ `git-as --force <役> commit ...`(または `HARNESS_ALLOW_UNTOUCHED=1`)を使用可。"
                )
    return None


# ---- Event handlers ----

def emit(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def handle_session_start(payload):
    with LockedState(payload) as state:
        for rr in discover_repos_from_payload(payload):
            ensure_repo(state, rr)
    emit({})


def handle_pre_invocation(payload):
    inv_num = payload.get("invocationNum", 0)
    if inv_num == 0:
        with LockedState(payload) as state:
            state["turn_touched"] = {r: [] for r in state["repos"]}
            state["pre_snapshots"] = {}
            state["stop_retries"] = 0
            for rr in discover_repos_from_payload(payload):
                ensure_repo(state, rr)
    emit({})


def extract_command_edited_files(command_str, base_cwd, depth=0):
    """run_command のコマンドラインから自コンテクストが明示的に作成・編集・削除した
    ファイルパス候補を {repo_root: set(rel_paths)} で抽出する。
    並行稼働中の別セッションが書いたファイルを拾わないよう git status 差分は使わない。
    """
    out = {}
    if not command_str or depth > MAX_DEPTH:
        return out
    try:
        sc = Scanner(command_str)
        sc.run(0)
    except ParseError:
        return out

    def record(cur_dir, raw_path):
        if not raw_path or raw_path == "-" or raw_path.startswith("/dev/"):
            return
        if "SUBST" in raw_path or any(ch in raw_path for ch in "*?[$"):
            return
        full = resolve_dir(cur_dir, raw_path)
        rr = find_repo_root(full)
        if not rr:
            return
        rel = to_repo_rel(rr, cur_dir, full)
        if rel:
            norm = normalize_rel_path(rel)
            if norm:
                out.setdefault(rr, set()).add(norm)

    cur_dir = base_cwd or os.getcwd()
    redirs_by_seg = {}
    for si, tgt in sc.redir_outs:
        redirs_by_seg.setdefault(si, []).append(tgt)

    for idx, (words, _raw) in enumerate(sc.segs):
        for tgt in redirs_by_seg.get(idx, []):
            record(cur_dir, tgt)
        w, envs = strip_prefix_with_env(words)
        if not w:
            continue
        cmd0 = os.path.basename(w[0])
        if cmd0 == "cd" and len(w) >= 2 and not w[1].startswith("-"):
            cur_dir = resolve_dir(cur_dir, w[1])
            continue
        if cmd0 in SHELLS:
            for k, a in enumerate(w[1:], 1):
                if a.startswith("-") and not a.startswith("--") and "c" in a and k + 1 < len(w):
                    sub_out = extract_command_edited_files(w[k + 1], cur_dir, depth + 1)
                    for rr, ps in sub_out.items():
                        out.setdefault(rr, set()).update(ps)
            continue
        if cmd0 == "eval":
            sub_out = extract_command_edited_files(" ".join(w[1:]), cur_dir, depth + 1)
            for rr, ps in sub_out.items():
                out.setdefault(rr, set()).update(ps)
            continue

        inv = extract_git_invocation(w, envs)
        if inv:
            eff_dir = cur_dir
            for cd_arg in inv["c_dirs"]:
                eff_dir = resolve_dir(eff_dir, cd_arg)
            if inv["sub"] in ("rm", "mv"):
                after_dd = False
                for a in inv["args"]:
                    if not after_dd and a == "--":
                        after_dd = True
                        continue
                    if not after_dd and a.startswith("-"):
                        continue
                    record(eff_dir, a)
            continue

        if cmd0 in ("touch", "rm", "tee"):
            after_dd = False
            vflags = {"-d", "-r", "-t"} if cmd0 == "touch" else set()
            i = 1
            while i < len(w):
                a = w[i]
                if not after_dd and a == "--":
                    after_dd = True
                    i += 1
                    continue
                if not after_dd and a in vflags:
                    i += 2
                    continue
                if not after_dd and a.startswith("-"):
                    i += 1
                    continue
                record(cur_dir, a)
                i += 1
        elif cmd0 in ("cp", "mv"):
            after_dd = False
            target_dir = None
            pos = []
            i = 1
            while i < len(w):
                a = w[i]
                if not after_dd and a == "--":
                    after_dd = True
                    i += 1
                    continue
                if not after_dd and a in ("-t", "--target-directory") and i + 1 < len(w):
                    target_dir = w[i + 1]
                    i += 2
                    continue
                if not after_dd and a.startswith("-"):
                    i += 1
                    continue
                pos.append(a)
                i += 1
            if target_dir:
                for src in pos:
                    if cmd0 == "mv":
                        record(cur_dir, src)
                    record(cur_dir, os.path.join(target_dir, os.path.basename(src.rstrip("/"))))
            elif len(pos) >= 2:
                dst = pos[-1]
                dst_full = resolve_dir(cur_dir, dst)
                for src in pos[:-1]:
                    if cmd0 == "mv":
                        record(cur_dir, src)
                    if os.path.isdir(dst_full):
                        record(cur_dir, os.path.join(dst, os.path.basename(src.rstrip("/"))))
                    else:
                        record(cur_dir, dst)
        elif cmd0 == "sed":
            has_inplace = False
            after_dd = False
            pos = []
            i = 1
            while i < len(w):
                a = w[i]
                if not after_dd and a == "--":
                    after_dd = True
                    i += 1
                    continue
                if not after_dd and (a == "-i" or a.startswith("-i") or a.startswith("--in-place")):
                    has_inplace = True
                    i += 1
                    continue
                if not after_dd and a in ("-e", "-f"):
                    i += 2
                    continue
                if not after_dd and a.startswith("-"):
                    i += 1
                    continue
                pos.append(a)
                i += 1
            if has_inplace:
                # -e/-f が無い場合 pos[0] はスクリプト本体
                used_ef = any(x in ("-e", "-f") for x in w[1:])
                files = pos if used_ef else pos[1:]
                for f in files:
                    record(cur_dir, f)

    # 末尾セグメント直後のリダイレクト(コマンド単語なし)
    for si, tgts in redirs_by_seg.items():
        if si >= len(sc.segs):
            for tgt in tgts:
                record(cur_dir, tgt)
    return out


def extract_patch_paths(targs):
    """apply_patch 等のパッチ本文から編集対象パスを抽出する。"""
    paths = []
    for key in ("Patch", "patch", "Input", "input", "Content", "content"):
        val = targs.get(key)
        if not isinstance(val, str) or not val:
            continue
        for m in re.finditer(r"^\*\*\* (?:Update|Add|Delete|Move to) File:\s*(.+?)\s*$", val, re.M):
            paths.append(m.group(1))
        for m in re.finditer(r"^\+\+\+\s+(?:b/)?([^\t\r\n]+)", val, re.M):
            p = m.group(1).strip()
            if p and p != "/dev/null":
                paths.append(p)
    return paths


def handle_pre_tool_use(payload):
    tc = payload.get("toolCall") or {}
    tname = str(tc.get("name") or "")
    targs = tc.get("args") or {}

    if tname in READONLY_TOOLS:
        emit({})
        return

    with LockedState(payload) as state:
        new_repos = discover_repos_from_payload(payload, targs)
        for rr in new_repos:
            ensure_repo(state, rr)

        # run_command に対する 2 重ガード(名義ガード + セッション境界ガード)
        if tname == "run_command":
            cmd = str(targs.get("CommandLine") or targs.get("command") or "")
            if cmd:
                plain_v = check_plain_git(cmd)
                if plain_v:
                    emit({
                        "decision": "deny",
                        "reason": (
                            "commit か annotated tag を作りうる操作(commit / commit-tree / merge / pull / revert / cherry-pick / rebase / am / tag -a -s -m -u -F)は素の git で打たない。"
                            "`git-as <役> ...` を使え(例: `git-as 鷹野 commit -m \"...\"`)。\n"
                            f"該当セグメント: {plain_v}"
                        ),
                    })
                    return
                boundary_err = check_commit_boundary(cmd, payload.get("cwd") or "", state)
                if boundary_err:
                    emit({"decision": "deny", "reason": boundary_err})
                    return

    emit({})


def handle_post_tool_use(payload):
    tc = payload.get("toolCall") or {}
    tname = str(tc.get("name") or "")
    targs = tc.get("args") or {}

    if tname in READONLY_TOOLS:
        emit({})
        return

    with LockedState(payload) as state:
        cwd = payload.get("cwd") or ""

        # 1. 書き込み系ツール引数から自コンテクストが編集・作成したパスを直接記録
        if tname in WRITE_TOOLS and isinstance(targs, dict):
            direct_paths = []
            for k in PATH_ARG_KEYS:
                v = targs.get(k)
                if isinstance(v, str) and v:
                    direct_paths.append(v)
            if tname == "apply_patch":
                direct_paths.extend(extract_patch_paths(targs))
            for v in direct_paths:
                full = v if os.path.isabs(v) else (os.path.join(cwd, v) if cwd else v)
                rr = find_repo_root(full)
                if rr:
                    ensure_repo(state, rr)
                    rel = to_repo_rel(rr, cwd or rr, full)
                    if rel:
                        mark_touched(state, rr, [rel])

        # 2. run_command 内の明示的なファイル操作(出力リダイレクト・cp/mv/rm/touch/tee/sed -i/git rm/git mv)のみ記録
        #    全リポの git status スナップショット差分は使わない(別セッションの並行書き出しを誤検知しないため)
        if tname == "run_command" and isinstance(targs, dict):
            cmd = str(targs.get("CommandLine") or targs.get("command") or "")
            if cmd:
                edited = extract_command_edited_files(cmd, cwd)
                for rr, rels in edited.items():
                    if not os.path.isdir(rr):
                        continue
                    smap = get_status_map(rr)
                    # 実リポ上で dirty になっているパスだけ確定記録(存在しない・変更なしのゴミを除外)
                    confirmed = [p for p in rels if p in smap]
                    if confirmed:
                        mark_touched(state, rr, confirmed)

    emit({})


def handle_stop(payload):
    term_reason = str(payload.get("terminationReason") or "")
    if term_reason and term_reason != "NO_TOOL_CALL":
        emit({"decision": ""})
        return

    with LockedState(payload) as state:
        retries = int(state.get("stop_retries") or 0)
        if retries >= MAX_STOP_RETRIES:
            emit({"decision": ""})
            return

        dirty_by_repo = {}
        for rr, files in (state.get("turn_touched") or {}).items():
            if not files or not os.path.isdir(rr):
                continue
            if is_merge_or_rebase_in_progress(rr):
                continue
            smap = get_status_map(rr)
            still_dirty = [p for p in files if p in smap]
            if still_dirty:
                dirty_by_repo[rr] = still_dirty

        if not dirty_by_repo:
            emit({"decision": ""})
            return

        state["stop_retries"] = retries + 1

    lines = [
        "このターンで触ったファイルに未コミットが残っている。ユーザーに「コミットしていいか」と確認を求めず、対象ファイルだけを名指しで stage して `git-as <役> commit` してから終われ(`git add -A` / `git add .` 禁止、他の未追跡・別作業ファイルを巻き込むな)。"
    ]
    for rr, files in dirty_by_repo.items():
        shown = ", ".join(files[:15]) + (
            " ほか %d 件" % (len(files) - 15) if len(files) > 15 else ""
        )
        lines.append(f"- {rr}: {shown}")
    emit({"decision": "continue", "reason": "\n".join(lines)})


def main():
    raw = sys.stdin.read()
    try:
        payload = json.loads(raw) if raw.strip() else {}
    except Exception:
        payload = {}
    if not isinstance(payload, dict):
        payload = {}

    ev = str(payload.get("hookEventName") or "")
    if ev == "SessionStart":
        handle_session_start(payload)
    elif ev == "PreInvocation":
        handle_pre_invocation(payload)
    elif ev == "PreToolUse":
        handle_pre_tool_use(payload)
    elif ev == "PostToolUse":
        handle_post_tool_use(payload)
    elif ev == "Stop":
        handle_stop(payload)
    else:
        emit({})


if __name__ == "__main__":
    try:
        main()
    except Exception:
        # fail open: 壊れた hook で全操作を塞がない
        try:
            emit({})
        except Exception:
            pass
        sys.exit(0)
