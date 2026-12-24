#!/usr/bin/env bats
# bats file_tags=component:agents

bats_require_minimum_version 1.5.0

# The stub stands in for the npm-installed QMD and prints what it was started
# with. Only a real run (`qmd doctor`) shows that QMD then uses the GPU.
setup() {
    SCRIPT="$BATS_TEST_DIRNAME/../../home/dot_local/bin/executable_qmd"
    export HOME="$BATS_TEST_TMPDIR/home" QMD_TEST_ROOT="$BATS_TEST_TMPDIR/root"
    DRIVERS="$QMD_TEST_ROOT/run/opengl-driver/share/vulkan/icd.d"
    LOADER="$HOME/.local/share/qmd/vulkan-loader/lib"
    mkdir -p "$HOME/.local/bin" "$HOME/.npm-global/bin" "$DRIVERS" "$LOADER"
    touch "$LOADER/libvulkan.so.1" "$DRIVERS"/{nvidia_icd.json,radeon_icd.x86_64.json,intel_icd.x86_64.json,nouveau_icd.x86_64.json,lvp_icd.x86_64.json}
    cp "$SCRIPT" "$HOME/.local/bin/qmd"
    chmod +x "$HOME/.local/bin/qmd"
    cat >"$HOME/.npm-global/bin/qmd" <<'STUB'
#!/usr/bin/env bash
printf 'driver=%s\nlibraries=%s\n' "${VK_DRIVER_FILES:-}" "${LD_LIBRARY_PATH:-}"
printf 'arg=<%s>\n' "$@"
exit "${STUB_EXIT:-0}"
STUB
    chmod +x "$HOME/.npm-global/bin/qmd"
    # A closed PATH: the real QMD must never start here and write to a real index.
    TOOLS="$(dirname "$(command -v env)"):$(dirname "$(command -v bash)")"
    export PATH="$HOME/.local/bin:$TOOLS"
    cd "$BATS_TEST_TMPDIR"
    unset VK_DRIVER_FILES LD_LIBRARY_PATH QMD_FORCE_CPU QMD_LLAMA_GPU
}

nvidia_running() {
    mkdir -p "$QMD_TEST_ROOT/proc/driver/nvidia"
    touch "$QMD_TEST_ROOT/proc/driver/nvidia/version"
}

@test "qmd uses the NVIDIA card when its driver is running" {
    nvidia_running
    run qmd embed
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "driver=$DRIVERS/nvidia_icd.json" ]
    [ "${lines[1]}" = "libraries=$QMD_TEST_ROOT/run/opengl-driver/lib:$LOADER" ]
}

@test "qmd uses the AMD or Intel chip when the NVIDIA driver is not running" {
    run qmd embed
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "driver=$DRIVERS/radeon_icd.x86_64.json:$DRIVERS/intel_icd.x86_64.json" ]
    [ "${lines[1]}" = "libraries=$LOADER" ]
}

@test "qmd still starts when the Vulkan loader or every known driver is missing" {
    rm "$LOADER/libvulkan.so.1"
    run qmd embed
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "driver=" ]
    touch "$LOADER/libvulkan.so.1"
    rm "$DRIVERS"/{nvidia,radeon,intel}_icd*
    run qmd embed
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "driver=" ]
}

@test "qmd changes nothing on macOS, WSL and other Linux systems" {
    rm -r "$QMD_TEST_ROOT/run"
    LD_LIBRARY_PATH=/own/lib run qmd status
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "driver=" ]
    [ "${lines[1]}" = "libraries=/own/lib" ]
}

@test "qmd keeps a GPU choice that is already set" {
    nvidia_running
    VK_DRIVER_FILES=/mine.json run qmd embed
    [ "${lines[0]}" = "driver=/mine.json" ]
    QMD_FORCE_CPU=1 run qmd embed
    [ "${lines[0]}" = "driver=" ]
    QMD_LLAMA_GPU=off run qmd embed
    [ "${lines[0]}" = "driver=" ]
}

@test "qmd keeps library paths that were already set" {
    LD_LIBRARY_PATH=/own/lib run qmd embed
    [ "${lines[1]}" = "libraries=$LOADER:/own/lib" ]
}

@test "qmd passes multi-line queries, spaces and the exit code through" {
    STUB_EXIT=3 run qmd query $'lex: one two\nvec: three' ''
    [ "$status" -eq 3 ]
    [ "${lines[2]}" = "arg=<query>" ]
    [ "${lines[3]}" = "arg=<lex: one two" ]
    [ "${lines[4]}" = "vec: three>" ]
    [ "${lines[5]}" = "arg=<>" ]
}

@test "qmd says how to install QMD when only this script exists" {
    rm "$HOME/.npm-global/bin/qmd"
    run -127 qmd status
    [ "$status" -eq 127 ]
    [[ "$output" == *"npm install -g @tobilu/qmd"* ]]
}
