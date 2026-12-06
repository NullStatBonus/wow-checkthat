"""Test-process isolation: a developer's ~/.checkthat.env, ./.ct.env and CT_* variables must not change what the tests run.

enter() points HOME and CT_ENV at an empty folder and file, removes CT_UI_SOURCE_* and CT_WOW/CT_WTF from os.environ and makes
ct.load_env() read only that empty file unless a test passes explicit paths. The returned function puts everything back."""
import os, shutil, sys, tempfile

DROP = ("CT_UI_SOURCE_ERA", "CT_UI_SOURCE_FOREVER", "CT_WOW", "CT_WTF")


def enter():
    tmp = tempfile.mkdtemp(prefix="ct-hermetic-")
    empty = os.path.join(tmp, "empty.env")
    open(empty, "w").close()
    saved = dict(os.environ)
    for k in DROP:
        os.environ.pop(k, None)
    os.environ["HOME"] = tmp
    os.environ["USERPROFILE"] = tmp
    os.environ["CT_ENV"] = empty
    patched = []
    ct = sys.modules.get("ct")
    if ct is not None and hasattr(ct, "load_env"):
        orig = ct.load_env
        ct.load_env = lambda paths=None, _orig=orig: _orig(paths or [empty])
        patched.append((ct, orig))
    cov = sys.modules.get("coverage")
    if cov is not None and hasattr(cov, "load_env") and hasattr(cov, "__file__") and os.path.basename(cov.__file__).startswith("coverage.py"):
        orig = cov.load_env
        cov.load_env = lambda: None
        patched.append((cov, orig))

    def leave():
        for mod, orig in patched:
            mod.load_env = orig
        os.environ.clear()
        os.environ.update(saved)
        shutil.rmtree(tmp, ignore_errors=True)
    return leave
