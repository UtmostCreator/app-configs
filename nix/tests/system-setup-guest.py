import functools
from contextlib import contextmanager

SETUP = "cd /home/alice/app-configs && HOST_PROFILE=linux-cli ENABLE_DOCKER=0 USER_NAME=alice bash ops/system-setup.sh"
APPLY = f"{SETUP} --apply"
# As a person starts it.
SUDO = "su - alice -c 'cd ~/app-configs && sudo HOST_PROFILE=linux-cli ENABLE_DOCKER=0 bash ops/system-setup.sh --apply'"
problems = []
print = functools.partial(print, flush=True)  # noqa: A001


def run(command, code=0):
    status, output = machine.execute(f"(\n{command}\n) 2>&1", timeout=600)
    if code is not None and status != code:
        raise Exception(f"exit {status}, not {code}: {command}\n{output}")
    return output.strip()


@contextmanager
def scenario(name):
    """A failure is reported at the end, so one run shows all of them."""
    with subtest(name):
        try:
            yield
            print(f"RESULT ok    {name}")
        except Exception as error:
            problems.append(name)
            print(f"RESULT FAIL  {name}\n{error}")


def equal(got, wanted, what):
    if got != wanted:
        raise Exception(f"{what}: {got!r}, not {wanted!r}")


def has(text, part):
    if part not in text:
        raise Exception(f"no {part!r} in:\n{text}")


def system():
    return run("readlink -f /run/current-system")


def files():
    return run("cd /etc/nixos && stat -c '%a %U %n' * && sha256sum *")


def shell(user):
    return run(f"getent passwd {user} | cut -d: -f7")


def configure(line):
    run(
        "cat > /etc/nixos/configuration.nix <<'NIX'\n"
        "{ config, lib, pkgs, ... }:\n{\n  imports = [ ./hardware-configuration.nix ];\n"
        f"  {line}\n}}\nNIX"
    )


def fsyncs(user, name):
    """How often the Nix daemon waits for the disk while this user builds something."""
    expression = (
        "derivation { name = \"" + name + "\"; system = \"x86_64-linux\"; builder = \"/bin/sh\";"
        " args = [ \"-c\" \"echo " + name + " > $out\" ]; }"
    )
    run(f"cat > /tmp/{name}.nix <<'NIX'\n{expression}\nNIX")
    run("systemctl start nix-daemon")
    machine.succeed(
        f"strace -f -o /tmp/{name}.trace -e trace=fsync,fdatasync,syncfs -p $(systemctl show -p MainPID --value nix-daemon) >/dev/null 2>&1 & echo $! > /tmp/strace.pid; sleep 1"
    )
    run(f"su - {user} -c 'NIX_REMOTE=daemon nix-build --no-out-link /tmp/{name}.nix'")
    run("kill $(cat /tmp/strace.pid); sleep 0.5")
    # The database of Nix waits for the disk in every case, by fdatasync.
    return int(run(f"grep -c ' fsync(' /tmp/{name}.trace || true"))


start_all()
machine.wait_for_unit("multi-user.target")
run(f"cp -r --no-preserve=mode,ownership {repository} /home/alice/app-configs && chown -R alice /home/alice/app-configs")
run("mkdir -p /etc/nixos && ln -s " + repository + "/nix/tests/system-setup-base.nix /etc/nixos/hardware-configuration.nix")
configure("time.timeZone = \"America/New_York\";")
first = system()

if part == "system":
    with scenario("the machine itself: no network, bob is not trusted, Nix does not wait for the disk yet"):
        machine.fail("timeout 3 bash -c '</dev/tcp/1.1.1.1/53'")
        has(run("su - bob -c 'nix store info --json'"), '"trusted":false')
        equal(fsyncs("bob", "before"), 0, "fsync calls of the daemon")

    with scenario("report, without root: names the files, changes nothing"):
        before = files()
        said = run(f"su - alice -c '{SETUP}'")
        has(said, "app-configs-system.nix")
        has(said, "Report only")
        equal(files(), before, "/etc/nixos")

    with scenario("the first imports list does not belong to this system: stop, and every file is back"):
        run(
            "cat > /etc/nixos/configuration.nix <<'NIX'\n"
            "{ ... }:\n{\n  specialisation.other.configuration = { imports = [ ]; };\n"
            "  imports = [ ./hardware-configuration.nix ];\n}\nNIX"
        )
        before = files()
        said = run(APPLY, None)
        has(said, "your system does not load ./app-configs-extra.nix")
        equal(files(), before, "/etc/nixos")
        equal(system(), first, "running system")

    with scenario("a configuration that does not build: every file is back, the system stays"):
        configure("time.timeZone = \"America/New_York\"; environment.etc.x.source = throw \"broken\";")
        before = files()
        said = run(APPLY, None)
        has(said, "restored every touched file")
        equal(files(), before, "/etc/nixos")
        equal(system(), first, "running system")
        configure("time.timeZone = \"America/New_York\";")

with scenario("apply: the settings are active"):
    print(run(f"time ({SUDO})"))
    has(run("grep imports /etc/nixos/configuration.nix"), "./app-configs-extra.nix")
    has(shell("alice"), "fish")
    equal(run("readlink /etc/localtime").split("/")[-1], "London", "time zone")
    equal(run("test -e /var/lib/systemd/linger/alice && echo yes"), "yes", "lingering")
    # Nobody asked for more rights.
    has(run("su - alice -c 'nix store info --json'"), '"trusted":false')
    has(run("su - bob -c 'nix store info --json'"), '"trusted":false')
    has(run("systemctl list-timers --all"), "nix-gc.timer")
applied = system()

if part == "system":
    with scenario("the Nix daemon waits for the disk, also for a user who is not trusted"):
        equal(run("nix config show fsync-store-paths"), "true", "fsync-store-paths")
        equal(run("nix config show fsync-metadata"), "true", "fsync-metadata")
        for user in ("alice", "bob"):
            count = fsyncs(user, f"after-{user}")
            print(f"{user}: {count} fsync calls")
            if not count:
                raise Exception(f"the daemon did not wait for the disk for {user}")

    with scenario("a second run changes nothing"):
        before = files()
        has(run(SUDO), "Nothing to add")
        equal(files(), before, "/etc/nixos")
        equal(system(), applied, "running system")

if part == "system":
    with scenario("trust on request: another download server works only then, and goes again"):
        # The one thing in reach here that needs it: a package without a known signature.
        drv = 'derivation { name = "unsigned"; system = "x86_64-linux"; builder = "/bin/sh"; args = [ "-c" "echo unsigned > $out" ]; }'
        path = run(f"cat > /tmp/unsigned.nix <<'NIX'\n{drv}\nNIX\nnix-build --store /srv/other --no-out-link /tmp/unsigned.nix 2>/dev/null")
        run(f"nix copy --no-check-sigs --from /srv/other --to file:///srv/cache {path}")
        fetch = f"su - alice -c 'nix-store -r {path} --option substituters file:///srv/cache?trusted=1'"
        said = run(fetch, None)
        has(said, "not a trusted user")
        machine.fail(f"test -e {path}")
        said = run(SUDO.replace("sudo ", "sudo TRUST_USER=1 "))
        has(said, "NOTE Nix trusts alice, which is equal to root")
        run(fetch)
        run(f"test -e {path}")
        run(SUDO.replace("sudo ", "sudo TRUST_USER=0 "))
        has(run("su - alice -c 'nix store info --json'"), '"trusted":false')
        equal(system(), applied, "running system")

    # From here on real Nix answers and the rebuild is left out: these systems were never built here.
    STUB = "cd /home/alice/app-configs && PATH=/srv/bin:$PATH HOST_PROFILE=linux-desktop"

    def etc_nixos(configuration, flake):
        """A new /etc/nixos with a flake, as text for `outputs`."""
        # The host keeps a file open for each one the guest remembers, and has a limit.
        run("sync; echo 2 > /proc/sys/vm/drop_caches")
        run("rm -rf /etc/nixos && mkdir -p /etc/nixos /srv/bin")
        run("printf '#!/bin/sh\\necho rebuild \"$@\"\\n' > /srv/bin/nixos-rebuild && chmod +x /srv/bin/nixos-rebuild")
        run(
            "cat > /etc/nixos/configuration.nix <<'NIX'\n{\n"
            '  boot.loader.grub.enable = false; fileSystems."/" = { device = "none"; fsType = "tmpfs"; };\n'
            f'  system.stateVersion = "25.11"; users.users.alice.isNormalUser = true;\n{configuration}\n}}\nNIX'
        )
        run(
            f'cat > /etc/nixos/flake.nix <<\'NIX\'\n{{ inputs.nixpkgs.url = "path:{nixpkgs}";\n'
            f"  outputs = {{ nixpkgs, ... }}: {flake}; }}\nNIX"
        )

    def effective(option):
        """The value in the system that nixos-rebuild would build."""
        return run(f"nix eval --no-write-lock-file --json '/etc/nixos#nixosConfigurations.nixos.config.{option}' 2>/dev/null")

    with scenario("a desktop flake that already loads the file of the version before: upgraded, and later preferences count"):
        etc_nixos(
            "  services.desktopManager.gnome.enable = true; services.displayManager.gdm.enable = true;\n"
            '  services.fwupd.enable = false; nix.settings.trusted-users = [ "@admins" ];',
            '{ nixosConfigurations.nixos = nixpkgs.lib.nixosSystem { system = "x86_64-linux";\n'
            "    modules = [ ./configuration.nix ./app-configs-extra.nix ]; }; }",
        )
        run(f"cp {repository}/tests/bash/fixtures/system-setup-old-module.golden /etc/nixos/app-configs-extra.nix")
        run(f"cp {repository}/nix/modules/nixos/docker.nix /etc/nixos/app-configs-docker.nix")
        run(f"cp {repository}/nix/modules/nixos/desktop-stability.nix /etc/nixos/app-configs-stability.nix")
        same = "cd /etc/nixos && sha256sum flake.nix configuration.nix"
        before = run(same)
        # A file of the version before could hold lines of yours: it asks, and changes nothing.
        old = files()
        has(run(f"{STUB} bash ops/system-setup.sh --apply", 1), "you did not allow it to replace: app-configs-extra.nix.")
        equal(files(), old, "/etc/nixos")
        said = run(f"{STUB} bash ops/system-setup.sh --apply --replace=app-configs-extra.nix")
        has(said, "Your own value stays for: services.fwupd.enable")
        has(said, "rebuild switch --flake /etc/nixos#nixos")
        equal(effective("services.fwupd.enable"), "false", "your value")
        equal(effective("services.tailscale.enable"), "true", "our value")
        # The old version trusted alice; that stays until it is turned off.
        for user in ("alice", "@admins", "root"):
            has(effective("nix.settings.trusted-users"), f'"{user}"')
        run(f"{STUB} TRUST_USER=0 ENABLE_TAILSCALE=0 SYSTEM_TIMEZONE=Asia/Tokyo bash ops/system-setup.sh --apply")
        run(f"{STUB} bash ops/system-setup.sh --apply")
        equal(effective("services.tailscale.enable"), "false", "changed preference")
        equal(effective("time.timeZone"), '"Asia/Tokyo"', "changed preference")
        if "alice" in effective("nix.settings.trusted-users"):
            raise Exception("alice is still trusted")
        # The whole system evaluates, its assertions too. Nothing is built.
        has(effective("system.build.toplevel.drvPath"), "-nixos-system-")
        equal(run(same), before, "flake.nix and configuration.nix")

    HOST = 'nixpkgs.lib.nixosSystem { system = "x86_64-linux"; modules = [ MODULES ]; }'
    shapes = {
        "our file only in a comment": "{ nixosConfigurations.nixos = "
        + HOST.replace("MODULES", "./configuration.nix /* ./app-configs-extra.nix */")
        + "; }",
        "the lists of a home and of another computer first": "{ homeConfigurations.alice = { modules = [ ./home.nix ]; };\n"
        "    nixosConfigurations.laptop = " + HOST.replace("MODULES", "./laptop.nix") + ";\n"
        "    nixosConfigurations.nixos = " + HOST.replace("MODULES", "./configuration.nix") + "; }",
        "one function that builds every computer": "let mkHost = f: "
        + HOST.replace("MODULES", "f")
        + "; in { nixosConfigurations = { nixos = mkHost ./configuration.nix; }; }",
    }
    for name, flake in shapes.items():
        with scenario(f"flake.nix with {name}: unchanged, and the module is loaded"):
            etc_nixos("  imports = [ ];", flake)
            before = run("sha256sum /etc/nixos/flake.nix")
            run(f"{STUB} USER_NAME=alice bash ops/system-setup.sh --apply")
            equal(run("sha256sum /etc/nixos/flake.nix"), before, "flake.nix")
            equal(effective("myConfig.systemSetup.user"), '"alice"', "the option of our module")
            equal(effective("programs.fish.enable"), "true", "our value")

    with scenario("flake.nix whose system does not use configuration.nix: stop, say so, change nothing"):
        etc_nixos("  imports = [ ];", "{ nixosConfigurations.nixos = " + HOST.replace("MODULES", "./host.nix") + "; }")
        run("sed 's/imports = . .;//' /etc/nixos/configuration.nix > /etc/nixos/host.nix")
        before = files()
        said = run(f"{STUB} USER_NAME=alice bash ops/system-setup.sh --apply", None)
        has(said, "your system does not load ./app-configs-extra.nix")
        equal(files(), before, "/etc/nixos")

if part == "system-recovery":
    with scenario("your own values win, and are named"):
        run("sed -i 's/^}$/  programs.fish.enable = false; nix.settings.fsync-store-paths = false;\\n}/' /etc/nixos/configuration.nix")
        said = run(APPLY)
        has(said, "Your own value stays for: programs.fish.enable, nix.settings.fsync-store-paths")
        if "WARN" in said:
            raise Exception(said)
        if "fish" in shell("alice"):
            raise Exception("fish is the login shell, but it is not in the system")
        equal(run("nix config show fsync-store-paths"), "false", "fsync-store-paths")

    with scenario("rollback: the earlier system is active again"):
        run("nixos-rebuild switch --rollback")
        equal(system(), applied, "running system")
        has(shell("alice"), "fish")
        equal(run("nix config show fsync-store-paths"), "true", "fsync-store-paths")

    with scenario("a power cut right after the new system was recorded: the next run finishes the work"):
        configure("environment.etc.marker.text = \"2\";")
        old = run("readlink -f /nix/var/nix/profiles/system")
        path = run('bash -lc "echo $NIX_PATH"')
        machine.succeed(
            f"systemd-run --unit=cut --setenv=HOME=/root --setenv=NIX_PATH={path}"
            f" --setenv=PATH=/run/current-system/sw/bin bash -c '{APPLY}'"
        )
        # The new system is recorded, and its activation starts.
        moved = f'test "$(readlink -f /nix/var/nix/profiles/system)" != {old}'
        machine.wait_until_succeeds(f"{moved} || systemctl is-failed cut", timeout=300)
        run(f"{moved} || {{ journalctl -u cut --no-pager | tail -40; false; }}")
        equal(run("systemctl is-active cut"), "active", "sys-setup at the power cut")
        machine.crash()
        machine.start()
        machine.wait_for_unit("multi-user.target")
        run("nix-store --verify-path $(nix-store -qR /nix/var/nix/profiles/system)")
        said = run(APPLY)
        has(said, "an earlier run did not end")
        has(said, "Finished what an earlier run began")
        run("test ! -e /etc/nixos.app-configs-unfinished")
        has(shell("alice"), "fish")
        equal(run("cat /etc/marker"), "2", "a setting of configuration.nix")

    MINE = ("app-configs-extra.nix", "app-configs-system.nix")
    REPLACE = APPLY + "".join(f" --replace={name}" for name in MINE)

    def cut_at(shims):
        """Start a run, and cut the power when one of these stand-in programs is reached."""
        run("rm -rf /srv/cut && mkdir -p /srv/cut")
        for name, text in shims.items():
            run(f"cat > /srv/cut/{name} <<'SH'\n#!/bin/sh\n{text}\nSH\nchmod +x /srv/cut/{name}")
        # Only what was there before the run is made safe here. The rest is up to sys-setup.
        run("sync")
        path = run('bash -lc "echo $NIX_PATH"')
        machine.succeed(
            f"systemd-run --unit=cut --setenv=HOME=/root --setenv=NIX_PATH={path}"
            f" --setenv=PATH=/srv/cut:/run/current-system/sw/bin bash -c '{REPLACE}'"
        )
        machine.wait_until_succeeds("test -e /run/reached || systemctl is-failed cut", timeout=300)
        run("test -e /run/reached || { journalctl -u cut --no-pager | tail -40; false; }")
        machine.crash()
        machine.start()
        machine.wait_for_unit("multi-user.target")

    def originals_are_named():
        """The next report names your files, and they are whole. No file is cut short."""
        said = run(SETUP)
        has(said, "an earlier run did not end")
        backup = run("head -n 1 /etc/nixos.app-configs-unfinished")
        for name in MINE:
            equal(run(f"sha256sum < {backup}/files/{name}"), mine[name], f"your {name} in the backup")
        run("cd /etc/nixos && for f in app-configs-*.nix configuration.nix; do test -s $f && nix-instantiate --parse $f >/dev/null || exit 1; done")
        return said, backup

    STOP = "touch /run/reached; exec sleep infinity"
    mine = {}

    with scenario("a power cut after the files were written, before the switch: your files are named, and whole"):
        configure("environment.etc.marker.text = \"3\";")
        run("echo '# my own line' >> /etc/nixos/app-configs-extra.nix; printf '# mine\\n{ }\\n' > /etc/nixos/app-configs-system.nix")
        mine = {name: run(f"sha256sum < /etc/nixos/{name}") for name in MINE}
        profile = "readlink -f /nix/var/nix/profiles/system"
        before = run(profile)
        cut_at({"nixos-rebuild": STOP})
        said, original = originals_are_named()
        for name in MINE:
            has(said, f"/etc/nixos/{name} as it was before: {original}/files/{name}")
        equal(run(profile), before, "the recorded system: nothing was switched")

    with scenario("a power cut while the files are put back: the first originals stay named, and a run ends the work"):
        for name in MINE:
            run(f"cp {original}/files/{name} /etc/nixos/{name}")
        cut_at({
            "nixos-rebuild": "exit 1",
            "mv": 'PATH=${PATH#*:}; mv "$@" || exit\ncase "$*" in *.restore-*) ' + STOP + ";; esac",
        })
        _, named = originals_are_named()
        equal(named, original, "the first backup")
        has(run(REPLACE), "Finished what an earlier run began")
        run("test ! -e /etc/nixos.app-configs-unfinished")
        equal(run("cat /etc/marker"), "3", "a setting of configuration.nix")
        has(run(APPLY), "Nothing to add")

if problems:
    raise Exception(f"{len(problems)} scenarios failed: {problems}")
