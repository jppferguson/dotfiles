"""Rela guard for Hermes: veto tool calls in a checkout whose .context/policy.yaml denies Hermes.

A shell wrapper cannot catch Hermes because it runs as a daemon, so this plugin asks personal-os's rela-guard
(apps/rela/dist/guard.js) on every pre_tool_call, passing the vendor of the model Hermes is configured with
(``unknown`` when it cannot be told, which the guard denies wherever any vendor is denied). It checks the terminal
working directory, any path the tool names and any absolute path inside a terminal command. Where no policy covers
a client checkout it allows but logs a warning. It stops accidents, not a determined bypass.
"""

from __future__ import annotations

import logging
import os
import re
import shutil
import subprocess
from pathlib import Path
from typing import Any, Optional

def _default_guard_js() -> Path:
    """The guard in whichever primary checkout has it: personal-os on the Mac mini, PersonalOS on the MacBook Pro."""
    candidates = [Path.home() / "Development/Personal" / name / "apps/rela/dist/guard.js" for name in ("personal-os", "PersonalOS")]
    return next((candidate for candidate in candidates if candidate.is_file()), candidates[0])


GUARD_JS = Path(os.environ.get("RELA_GUARD_JS") or _default_guard_js())
PATH_ARGS = ("path", "file_path", "workdir", "cwd")
COMMAND_ARGS = ("command",)
# Kept short: a guard that never answers counts as not having run, which fails closed where a policy applies.
GUARD_TIMEOUT_SECONDS = float(os.environ.get("RELA_GUARD_TIMEOUT", "8"))
# Where client checkouts live. Without a policy there the guard allows but warns (Jamie, doto 09652b58).
CLIENTS_ROOT = Path(os.environ.get("RELA_GUARD_CLIENTS_ROOT", Path.home() / "Development/Clients"))

# Words of a shell command (quoted and bare parts with no space between are one word), the same tokens the Claude
# hook's jq filter scans.
COMMAND_TOKEN = re.compile(r"(?:\"(?:[^\"\\]|\\.)*\"|'[^']*'|[^\s;|&()<>`\"'])+")
QUOTES = re.compile(r"[\"']")
PARENT_SEGMENT = re.compile(r"(?:^|/)\.\.(?:/|$)")
ASSIGNMENT_PREFIX = re.compile(r"^[A-Za-z0-9_-]+=")
HOME_PREFIX = re.compile(r"^(?:~|\$\{?HOME\}?)(?=/|$)")

logger = logging.getLogger("rela-guard")
_warned: set[str] = set()

# Hermes provider ids and model-name prefixes to the vendor slugs of @personal-os/shared's AI_VENDORS.
PROVIDER_VENDORS = {
    "openai": "openai",
    "openai-codex": "openai",
    "codex": "openai",
    "anthropic": "anthropic",
    "claude": "anthropic",
    "nous": "nous",
    "xai": "xai",
    "grok": "xai",
    "copilot": "github",
    "github-copilot": "github",
}
MODEL_VENDORS = {
    "gpt-": "openai",
    "o1": "openai",
    "o3": "openai",
    "o4": "openai",
    "codex": "openai",
    "openai/": "openai",
    "claude": "anthropic",
    "anthropic/": "anthropic",
    "hermes": "nous",
    "nousresearch/": "nous",
    "grok": "xai",
    "x-ai/": "xai",
}


def configured_vendor(config: Any) -> str:
    """The vendor of Hermes's configured model, or "unknown" when the config does not settle it."""
    model = config.get("model") if isinstance(config, dict) else None
    if not isinstance(model, dict):
        return "unknown"
    provider = str(model.get("provider") or "").lower()
    if provider in PROVIDER_VENDORS:
        return PROVIDER_VENDORS[provider]
    name = str(model.get("default") or "").lower()
    for prefix, vendor in MODEL_VENDORS.items():
        if name.startswith(prefix):
            return vendor
    return "unknown"


def _load_vendor() -> str:
    hermes_home = Path(os.environ.get("HERMES_HOME", Path.home() / ".hermes"))
    try:
        import yaml

        return configured_vendor(yaml.safe_load((hermes_home / "config.yaml").read_text()))
    except Exception:
        return "unknown"


def _walk_policy(start: Path) -> Optional[Path]:
    path = start
    while not path.is_dir() and path != path.parent:
        path = path.parent
    for directory in (path, *path.parents):
        candidate = directory / ".context" / "policy.yaml"
        if candidate.is_file():
            return candidate
    return None


def absolute_path(token: str, cwd: str) -> str:
    """The token made absolute against cwd. One with a .. segment is resolved physically (symlinks followed, as the OS
    does) where its directory exists, never collapsed lexically: with /open/link -> /Clients/acme/sub,
    /open/link/../.env is /Clients/acme/.env. Where the directory does not exist it is passed uncollapsed and the
    policy walk climbs to the nearest existing directory."""
    if not token.startswith("/"):
        token = os.path.join(cwd, token[2:] if token.startswith("./") else token)
    if not (PARENT_SEGMENT.search(token) or "/./" in token or token.endswith("/.")):
        return token
    if os.path.isdir(token):
        return os.path.realpath(token)
    directory, base = os.path.split(token)
    if os.path.isdir(directory):
        return os.path.join(os.path.realpath(directory), base)
    return token


def command_paths(command: str, cwd: Optional[str] = None) -> list[str]:
    """Paths in a shell command: words after any --flag= or VAR= prefix, ~ and $HOME expanded. Absolute paths, and
    relative ones that start with ./ or contain a .. segment (those can leave the cwd), are made absolute against cwd.

    Other relative paths resolve under the cwd, which is checked anyway. Paths built at run time are not seen.
    """
    home = str(Path.home())
    cwd = cwd or os.getcwd()
    found = []
    for token in COMMAND_TOKEN.findall(command):
        token = QUOTES.sub("", token)
        token = HOME_PREFIX.sub(lambda _: home, ASSIGNMENT_PREFIX.sub("", token, count=1), count=1)
        if token.startswith(("/", "./")) or PARENT_SEGMENT.search(token):
            found.append(absolute_path(token, cwd))
    return found


def _primary_from_dotgit(path: Path) -> Optional[Path]:
    """The primary checkout read from a linked worktree's .git file, for when the git binary cannot answer."""
    for directory in (path, *path.parents):
        dotgit = directory / ".git"
        if dotgit.is_dir():
            return None
        if not dotgit.is_file():
            continue
        try:
            text = dotgit.read_text().strip()
            if not text.startswith("gitdir:"):
                return None
            git_dir = (directory / text[len("gitdir:"):].strip()).resolve()
            commondir = git_dir / "commondir"
            common = (git_dir / commondir.read_text().strip()).resolve() if commondir.is_file() else git_dir
        except OSError:
            return None
        return common.parent if common.name == ".git" else None
    return None


def _primary_checkout(start: Path) -> Optional[Path]:
    """The primary checkout's root when start is inside a linked worktree of another checkout."""
    path = start
    while not path.is_dir() and path != path.parent:
        path = path.parent
    try:
        paths = [
            subprocess.run(
                ["git", "-C", str(path), "rev-parse", "--path-format=absolute", flag],
                capture_output=True, text=True, timeout=GUARD_TIMEOUT_SECONDS, check=True,
            ).stdout.strip()
            for flag in ("--git-common-dir", "--git-dir")
        ]
    except subprocess.CalledProcessError:
        # Also the plain "not a git repository" answer, so only a worktree's .git file can change the outcome.
        return _primary_from_dotgit(path)
    except (OSError, subprocess.SubprocessError):
        # No git binary, or git hung: read the layout from disk so a policy in the primary checkout still applies.
        return _primary_from_dotgit(path)
    common, git_dir = paths
    if common == git_dir or Path(common).name != ".git":
        return None
    return Path(common).parent


def _find_policy(target: str) -> Optional[Path]:
    """The nearest policy at or above target, else the one above the primary checkout of a linked worktree."""
    start = Path(target)
    found = _walk_policy(start)
    if found:
        return found
    primary = _primary_checkout(start)
    return _walk_policy(primary) if primary else None


def _node() -> Optional[str]:
    explicit = os.environ.get("RELA_GUARD_NODE")
    if explicit:
        return explicit
    # A launchd daemon's PATH often lacks mise, so fall back to its shims explicitly.
    return shutil.which("node") or shutil.which("node", path=str(Path.home() / ".local/share/mise/shims"))


def check(cwd: str, paths: list[str], vendor: str) -> Optional[str]:
    """None to allow, or the reason to block."""
    node = _node()
    status = "not installed"
    if GUARD_JS.is_file() and node:
        args = [node, str(GUARD_JS), "--tool", "hermes", "--vendor", vendor, "--cwd", cwd]
        for target in paths:
            args += ["--path", target]
        try:
            run = subprocess.run(
                args, cwd=GUARD_JS.parent, capture_output=True, text=True, timeout=GUARD_TIMEOUT_SECONDS
            )
            if run.returncode == 0:
                return None
            if run.returncode == 1:
                return run.stderr.strip()
            status = f"exit {run.returncode}"
        except (OSError, subprocess.TimeoutExpired) as error:
            status = type(error).__name__

    # The guard could not answer: fail closed only where a policy applies.
    for target in [cwd, *paths]:
        policy = _find_policy(os.path.join(cwd, target))
        if policy:
            return (
                f"rela guard: hermes is denied: {policy} applies here but {GUARD_JS} did not run ({status}), "
                "so failing closed"
            )
    return None


def unguarded_warnings(targets: list[str]) -> list[str]:
    """A warning for each absolute path under CLIENTS_ROOT that no policy covers. It never blocks."""
    warnings = []
    for target in targets:
        path = Path(target)
        if not path.is_absolute() or (path != CLIENTS_ROOT and CLIENTS_ROOT not in path.parents):
            continue
        if _find_policy(target):
            continue
        warnings.append(f"rela guard: warning: no .context/policy.yaml covers {target}, so hermes is not guarded there")
    return warnings


def pre_tool_call(tool_name: str = "", args: Optional[dict] = None, **_: Any) -> Optional[dict]:
    args = args if isinstance(args, dict) else {}
    cwd = os.environ.get("TERMINAL_CWD") or os.getcwd()
    paths = [value for key in PATH_ARGS if isinstance(value := args.get(key), str) and value]
    for key in COMMAND_ARGS:
        if isinstance(command := args.get(key), str):
            paths += command_paths(command, cwd)
    reason = check(cwd, paths, _load_vendor())
    if reason:
        return {"action": "block", "message": reason}
    # Logged once per path per daemon, since this runs on every tool call.
    for warning in unguarded_warnings([cwd, *paths]):
        if warning not in _warned:
            _warned.add(warning)
            logger.warning(warning)
    return None


def register(ctx: Any) -> None:
    ctx.register_hook("pre_tool_call", pre_tool_call)
