set_languages("c++20")
set_version("1.0.2")

-- MSVC has no gcov runtime, so only add the coverage mode where it can work.
if is_plat("windows") then
    add_rules("mode.debug", "mode.release")
else
    add_rules("mode.debug", "mode.release", "mode.coverage")
end

-- Pin abseil to the version the CMake build uses. 20260526.0 includes
-- <bmi2intrin.h> directly when __BMI2__ is defined, which GCC 16 rejects
-- ("include <x86gprintrin.h> instead") on Ubuntu 26.04 x86-64-v3 runners.
add_requires("doctest", "abseil 20260107.1", "nlohmann_json")

-- testcases/*.json are opened relative to the project dir at runtime
set_rundir(os.projectdir())

-- ---------------------------------------------------------------------------
-- Options (mirror the CMake configuration)
-- ---------------------------------------------------------------------------
option("tests")
    set_default(true)
    set_showmenu(true)
    set_description("Build the doctest suite")

option("standalone")
    set_default(true)
    set_showmenu(true)
    set_description("Build the standalone example and figure generator")

option("native")
    set_default(false)
    set_showmenu(true)
    set_description("Tune release builds for the host CPU")

-- Coverage is gcov-based (GCC/Clang). MSVC has no gcov runtime, so warn instead
-- of silently pretending the build is instrumented.
if is_mode("coverage") and is_plat("windows") then
    print("warning: coverage mode requires GCC/Clang (gcov); MSVC builds will not be instrumented")
end

-- xmake scopes root-level target settings to the most recent option(), so the
-- settings shared by every target live here and are applied inside each target.
function project_settings()
    add_includedirs("include")

    -- sibling header include directories (read-only, resolved by relative path)
    local sibling_includes = {
        "../digraphx-cpp/include",
        "../fractions-cpp/include",
        "../mywheel-cpp/include",
        "../netlistx-cpp/include",
        "../physdes-cpp/include",
        "../py2cpp/include",
        "../xnetwork-cpp/include",
    }
    for _, dir in ipairs(sibling_includes) do
        add_includedirs(dir)
    end

    if is_mode("release") then
        set_optimize("fastest")
    end

    -- Host-native tuning is opt-in: it makes binaries non-portable and builds
    -- non-reproducible, so it is off by default.
    if is_plat("linux") then
        set_warnings("all", "error")
        -- Termux/Android ships its libc++ headers under $PREFIX
        local prefix = os.getenv("PREFIX")
        if prefix then
            add_cxflags("-Wno-unused-command-line-argument", {force = true})
            add_sysincludedirs(prefix .. "/include/c++/v1", prefix .. "/include", {public = true})
        end
        if is_mode("release") and has_config("native") then
            add_cxflags("-march=native", "-mtune=native", {force = true})
        end
    elseif is_plat("windows") then
        add_cxflags("/EHsc /utf-8 /W4 /WX /wd4702", {force = true})
        if is_mode("release") and has_config("native") then
            add_cxflags("/arch:AVX2", {force = true})
        end
    end
end

-- ---------------------------------------------------------------------------
-- Library target
-- ---------------------------------------------------------------------------
target("NnsPlace")
    set_kind("static")
    add_files("source/*.cpp")
    -- physdes-cpp global router (explicitly instantiated for Point<int,int>)
    add_files("../physdes-cpp/source/global_router.cpp")
    add_packages("abseil", "nlohmann_json", {public = true})
    add_headerfiles("include/(nnsplace/**.hpp)", "include/(fractions/**.hpp)")
    add_includedirs("include", {public = true})
    add_rules("utils.install.cmake_importfiles")
    project_settings()

-- ---------------------------------------------------------------------------
-- Tests
-- ---------------------------------------------------------------------------
if has_config("tests") then
    target("test_nnsplace")
        set_kind("binary")
        add_deps("NnsPlace")
        add_files("test/source/*.cpp")
        add_packages("doctest", "abseil")
        add_tests("default")
        project_settings()
end

-- ---------------------------------------------------------------------------
-- Standalone example + figure generator
-- ---------------------------------------------------------------------------
if has_config("standalone") then
    target("nnsplace_standalone")
        set_kind("binary")
        add_deps("NnsPlace")
        add_files("standalone/source/main.cpp")
        add_packages("abseil", "nlohmann_json")
        project_settings()

    target("nnsplace_figures")
        set_kind("binary")
        add_deps("NnsPlace")
        add_files("experiments/figures.cpp")
        add_packages("abseil", "nlohmann_json")
        project_settings()
end
