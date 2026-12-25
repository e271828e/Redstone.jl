"""What `bench` and `mutants` share: copies of this checkout's trees, and Julia processes that run in them."""
import os, pathlib, shutil, signal, subprocess

HERE = pathlib.Path(__file__).resolve().parent
REPO = pathlib.Path(subprocess.check_output(["git", "-C", str(HERE), "rev-parse", "--show-toplevel"], text=True).strip())
CACHE = pathlib.Path(os.environ.get("XDG_CACHE_HOME", pathlib.Path.home() / ".cache"))
RUNNING = set()   # the processes that `run` waits for


def git(*args, **kw):
    return subprocess.run(["git", "-C", str(REPO), *args], check=True, stdout=subprocess.PIPE, **kw).stdout


def kill(p):
    try:
        os.killpg(p.pid, signal.SIGKILL)
    except ProcessLookupError:
        pass


def run(command, env, timeout, cwd=None):
    """Run a command in its own process group. The group alone is killed, on a timeout or a stop."""
    p = subprocess.Popen(command, env=env, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                         errors="replace", start_new_session=True)
    RUNNING.add(p)
    try:
        out, _ = p.communicate(timeout=timeout)
        return p.returncode, out
    except subprocess.TimeoutExpired:
        kill(p)
        return -9, p.communicate()[0] + f"\nkilled after {timeout:.0f} s"
    except BaseException:
        kill(p)
        p.wait()
        raise
    finally:
        RUNNING.discard(p)


def need_manifest():
    if not (REPO / "Manifest.toml").exists():
        raise SystemExit(f"{REPO} has no Manifest.toml. Resolve the project, or copy the main checkout's.")


def working_tree(scratch):
    """The tree of the checkout with its uncommitted changes, and git's environment for it. `scratch` must outlive its use."""
    # A throwaway index and object folder, so the repository's own are not written.
    objects = REPO / git("rev-parse", "--git-path", "objects", text=True).strip()
    (scratch / "objects").mkdir(exist_ok=True)
    env = dict(os.environ, GIT_INDEX_FILE=str(scratch / "index"), GIT_OBJECT_DIRECTORY=str(scratch / "objects"),
               GIT_ALTERNATE_OBJECT_DIRECTORIES=str(objects))
    git("read-tree", "HEAD", env=env)
    git("add", "-A", env=env)
    return git("write-tree", env=env, text=True).strip(), env


def export(tree, env, folder, paths=()):
    """Write a tree, or the named paths of it, and this checkout's manifest to a new folder."""
    partial = folder.with_name(folder.name + ".partial")
    shutil.rmtree(partial, ignore_errors=True)
    partial.mkdir(parents=True)
    subprocess.run(["tar", "-x", "-C", str(partial)], input=git("archive", tree, "--", *paths, env=env), check=True)
    shutil.copy(REPO / "Manifest.toml", partial)
    partial.rename(folder)


def julia_binary():
    """The binary itself, since juliaup's launcher would stand between it and a kill, and its version."""
    return subprocess.check_output(["julia", "--startup-file=no", "-e",
        "println(joinpath(Sys.BINDIR, \"julia\")); print(VERSION)"], text=True).splitlines()


def julia_env(depot):
    """An environment without the caller's Julia settings, whose compiled code goes to `depot`."""
    env = {k: v for k, v in os.environ.items() if not k.startswith("JULIA_")}
    behind = os.environ.get("JULIA_DEPOT_PATH", str(pathlib.Path.home() / ".julia") + ":")
    env.update(JULIA_DEPOT_PATH=f"{depot}:{behind}", JULIA_LOAD_PATH="@", JULIA_PKG_OFFLINE="true")
    return env
