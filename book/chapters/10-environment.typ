#import "../lib.typ": *

= Setting Up the Receiver Project <ch-env>

#step[Goal]
An empty `phocon` git repository containing a `receiver/` Python project with
its own virtual environment, pinned dependencies and a working `pytest`.

#step[Prerequisites]
- A Linux PC (the author used EndeavourOS, an Arch derivative, kernel 6.18).
- Python *3.11 or newer*. Both pinned libraries require it.
- A terminal and a text editor.

#step[Concepts]

=== Why a virtual environment

A *virtual environment* (venv) is a private directory of Python packages for one
project. It keeps Phocon's exact library versions away from your system Python
and from your other projects. Odoo developers know the problem it solves: two
projects that need different versions of the same library.

=== Why pin exact versions

`requirements.txt` lists exact versions (`==`). Anyone who installs from it,
including you in a year's time, gets the same code the book was tested with.
`pyproject.toml` declares the looser range the package is _compatible_ with
(`>=17.2,<18`). Pins are for reproducing; ranges are for compatibility.

#table(
  columns: (auto, auto, 1fr),
  table.header([Package], [Version], [Why]),
  [`websockets`], [17.2], [WebSocket server built on `asyncio`. 17.3 was skipped because it was only days old when the book was written.],
  [`evdev`], [2.0.0], [Python bindings for Linux input devices, including `UInput`.],
  [`pytest`], [8.4.2], [Test runner (development only).],
)

=== `evdev` is compiled on your machine

`evdev` is published on PyPI only as source code, with no pre-built "wheel". `pip`
therefore compiles a small C extension against your kernel headers during
installation, so you need a C compiler and the Linux API headers.

#step[Implementation]

Install the system packages:

```sh
# Arch / EndeavourOS / Manjaro (verified)
sudo pacman -S --needed git python base-devel linux-api-headers

# Debian / Ubuntu (not verified by the author)
sudo apt install git python3 python3-venv python3-dev build-essential linux-libc-dev

# Fedora (not verified by the author)
sudo dnf install git python3 python3-devel gcc kernel-headers
```

Check your Python version:

```sh
python3 --version        # must print 3.11 or newer
```

Create the repository and the receiver project:

```sh
mkdir phocon && cd phocon
git init
mkdir -p receiver/phocon_receiver receiver/tests
```

Create the following files exactly as listed. First, the dependency pins:

#src("m1", "receiver/requirements.txt")
#src("m1", "receiver/requirements-dev.txt")

Next, the package description, which makes `phocon_receiver` installable:

#src("m1", "receiver/pyproject.toml")

Then the package marker, and two ignore files so that generated files never end
up in git:

#src("m1", "receiver/phocon_receiver/__init__.py")
#src("m1", ".gitignore")
#src("m1", "receiver/.gitignore")

Now create the virtual environment and install everything:

```sh
cd receiver
python3 -m venv .venv
source .venv/bin/activate          # your prompt now starts with (.venv)
pip install -r requirements-dev.txt
pip install -e .
```

#step[Code walkthrough]

/ `requirements-dev.txt`, line 2: `-r requirements.txt` includes the runtime
  pins, so one command installs both runtime and test dependencies.
/ `pyproject.toml`, `[build-system]`: tells `pip` to use setuptools to build the
  package. Version 77 or newer understands the `license = "MIT"` syntax.
/ `requires-python = ">=3.11"`: `pip` refuses to install on older Pythons
  instead of failing later with a confusing error.
/ `[project.scripts]`: creates a `phocon-receiver` command in the venv that
  calls `phocon_receiver.server:main`. We write that function in the next
  chapter.
/ `[tool.setuptools] packages`: lists the one package to install. Without it,
  setuptools might try to package `tests/` and `scripts/` too.
/ `pip install -e .`: an _editable_ install. Python imports `phocon_receiver`
  directly from your source folder, so edits take effect without reinstalling.

#step[Execution]

```sh
pip list | grep -iE "websockets|evdev|pytest"
python -c "import evdev, websockets; print('imports ok')"
```

#step[Expected result]

```output
evdev            2.0.0
phocon-receiver  0.1.0   /…/phocon/receiver
pytest           8.4.2
websockets       17.2
imports ok
```

#step[Verification]

```sh
which python    # must point inside receiver/.venv/
pytest          # runs, but finds no tests yet
```

`pytest` should report `no tests ran`. That is expected: we write the first
test in the next chapter.

#step[Troubleshooting]

/ `error: command 'gcc' failed` or `linux/input.h: No such file`: The compiler
  or kernel headers are missing. Install the system packages listed above, then
  run `pip install -r requirements-dev.txt` again.
/ `ERROR: Package 'phocon-receiver' requires a different Python`: Your
  `python3` is older than 3.11. Install a newer Python (for example with your
  distribution or `pyenv`) and recreate the venv.
/ `ModuleNotFoundError` later on: The venv is not active. Run
  `source .venv/bin/activate` in every new terminal, or call
  `.venv/bin/python` directly.
/ `externally-managed-environment`: You ran `pip` outside the venv. Activate it
  first; never install project packages into the system Python.

#step[Checkpoint]
- ☐ `python3 --version` is 3.11 or newer.
- ☐ `receiver/.venv` exists and `which python` points into it.
- ☐ `import evdev, websockets` works.
- ☐ `pip install -e .` succeeded.
