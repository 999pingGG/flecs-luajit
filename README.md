# flecs-luajit
[![License: WTFPL](https://img.shields.io/badge/License-WTFPL-brightgreen.svg)](http://www.wtfpl.net/about/)
![WIP](https://img.shields.io/badge/WIP-red)

**WIP** single-file and pure Lua bindings for [Flecs](https://github.com/SanderMertens/flecs/) using the LuaJIT FFI. The
aim is to implement at least all the basic Flecs' features that allow making a game. Unsafer operations are not
implemented yet. Based on [https://github.com/flecs-hub/flecs-lua/]()

A fair attempt is made at making this library safe to expose to untrusted/sandboxed code; for example, for enabling
third-party mods in a game that uses this. **But I can't give any kind of security guarantee** because this stuff is
hella hard. I am auditing only for memory bugs: prevent exposing pointer arithmetic to client code, dangling pointers,
double-frees, that sorta thing. I am not aiming to prevent client code getting into an infinite loop or allocating 999
TB of RAM. If a mod freezes the game, either you or the OS force-close it. If it freezes the entire computer, you reset
the computer. Then you delete the mod and carry on. But I'm seeking and destroying vulnerabilities that allow running
nefarious code or stealing your cat pics.

## How to build and run the tests

- I only test this stuff with the latest git HEAD of Flecs and LuaJIT at the time of this repo's commit! (for now?)
- Do a standard CMake build. This will automagically run `tools/preprocess.sh or tools/preprocess.ps1` having the project root as the
current working directory every time the Lua source or the Flecs header change. The script generates the FFI cdefs for
Flecs from `vendor/flecs/flecs.h`, appends `src/ecs.lua` and generates the final Lua file, ready to use, in
`distr/ecs.lua`. In W\*ndows, you need PowerShell and `cl.exe` available in your `PATH`, for example by executing it in
a "Command Prompt for VS 20xx," available from the start menu.
- Download, compile and install LuaJIT following the directions in the [official webpage](https://luajit.org/), or just
install it from your distro's package repositories, but I haven't tried this.
- **For W\*ndows only**: after compiling LuaJIT, copy or symlink `lua51.dll`, `lua51.exp`, `lua51.lib` and `lua51.pdb`
found at `luajit/src` after the build to this project's directory `vendor/luajit/lib`. Copy `lua.h`, `luaconf.h`,
`lualib.h` and `lauxlib.h` to `vendor/luajit/include/luajit-2.1`. Blame W*ndows for not having a standard way to
install development libraries.
- When running the test program, make sure the `distr/ecs.lua` and `src/tests.lua` files are available in the current
working directory. CMake takes care of this automagically (copies the files to the binary directory).

## Embedding into another app

On the Lua side, you only need `distr/ecs.lua`, the standard Lua libraries, and the FFI, BitOp and string buffer
LuaJIT libraries, all included with the latest LuaJIT commits. On the C side, your app needs to export Flecs' symbols,
which *nix compilers do by default. For W\*ndows, you need to comment out the second line `#define flecs_STATIC` in
`flecs.h` and define `flecs_EXPORTS`, probably unless you use Flecs as a DLL, but I haven't tested this. Also, it's
important to define `FLECS_SOFT_ASSERT` to make Flecs do some checks and allow for recoverable errors, specially if you
run third-party code, like game mods! Finally, just run `ecs.lua` however you want. It returns the entire module as a
table.

`world:new_struct(name, description)` accepts nonempty descriptors such as `{ float x; float y; u64 owner; }`,
with up to 32 scalar fields. Supported types are `bool`, `char`, `byte`, `u8/u16/u32/u64`, `i8/i16/i32/i64`, `f32/f64`,
`ecs_entity_t`, and `ecs_id_t`. The equivalent fixed-width C integer names (for example, `int32_t`, etc.),
`int`, `float`, and `double` are also accepted. Pointers, arrays, nested types, callbacks, and arbitrary C syntax are
rejected. Type aliases in the world do not change the interpretation of these descriptors.

`world:set()` and `world:singleton_set()` accept a table initializer or an exact component value returned by `get()`.
Raw byte strings, pointers, arrays, and values of other component types are rejected. `world:info()` returns an
independent Lua table snapshot.

`world:query(expr, { cached = 'auto' })` returns a query handle and its entity ID, or `nil` as the second result
for an anonymous query. Run it with `query:each(callback)`. Query callbacks can yield. Queries and systems accept
`'default'`, `'auto'`, `'all'`, and `'none'` for `cached`.

`world:system(expr, { cached = 'auto' }):each(callback)` registers an `OnUpdate` system and returns its entity ID.
Use `world:progress(dt)` to run a frame, `world:run(system, dt)` to run one system, or
`world:run_pipeline(pipeline, dt)` to run a pipeline. System callbacks can iterate existing queries on the same
world, and both callbacks must finish without yielding. An error stops that system's remaining rows, and the
execution call throws one line per failed system after the other systems run.
Use `world:delete(system)` to remove a system early or release a callback that captures its own world.

Both forms of `:each(callback, { include_entities = true })` pass the entity ID before the component arguments.
Missing or unsupported values are `nil`. `[in]` is read-only, `[inout]` allows edits, and `[out]` requires initializing
every member. Owned fields are writable by default. Shared fields are read-only by default. Edits take effect when
the row callback succeeds. Copy component values you want to keep and wait until traversal ends before changing
entity structure or calling `world:set()` on that world.

`world:stats()` records the first measurement. Call `stats:update()` to record another. `stats.history` holds up
to 60 measurements, newest first. For example, `stats.history[1].performance_fps_avg` gives the latest FPS average.
Measurement fields follow the names `group_metric_avg`, `group_metric_min`, `group_metric_max`, and
`group_metric_value`. For counters, `value` is the cumulative total.

Save individual values if you need them after later updates. `stats:snapshot()` returns an independent snapshot
with zero-based sample indices.

`world:script_run(name, code, options)` runs FlecsScript. All arguments are optional! Though running an empty script is not
very useful. `options` is an optional table containing the booleans `ir` and `skip_unknown`. Refer to the Flecs'
documentation for `ecs_script_eval_desc_t`.

## Configuration

When running `tools/preprocess.sh`, any arguments you pass will be forwarded to `cc`. Therefore, you are able to
customize Flecs' macros. Notably, you can customize `ecs_float_t` and `ecs_ftime_t` to use double precision, for
example with `./tools/preprocess.sh -Decs_ftime_t=double -Decs_float_t=double`. You MUST make sure to preprocess and
compile `flecs.c` with the same definitions, otherwise chaos will ensue!

## TODO
- Ensure the library is more or less safe to expose to third-party code, like mods.
- Allow for custom `ecs_os_api_t`.
