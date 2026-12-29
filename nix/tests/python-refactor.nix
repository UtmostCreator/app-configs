# Use the repository's pytest policy. Fixtures create their own Git repos.
pkgs:
pkgs.runCommand "python-refactor"
  {
    nativeBuildInputs = [
      pkgs.git
      (pkgs.python3.withPackages (ps: [ ps.pytest ]))
    ];
  }
  ''
    export HOME="$TMPDIR/home"
    mkdir -p "$HOME" ops tests/python
    cp ${../../pyproject.toml} pyproject.toml
    cp ${../../ops/refactor.py} ops/refactor.py
    cp ${../../tests/python/test_refactor.py} tests/python/test_refactor.py
    python3 -m pytest -q tests/python/test_refactor.py
    touch "$out"
  ''
