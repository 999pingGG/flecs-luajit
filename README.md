# flecs-luajit
[![License: WTFPL](https://img.shields.io/badge/License-WTFPL-brightgreen.svg)](http://www.wtfpl.net/about/)
![WIP](https://img.shields.io/badge/WIP-red)

**WIP** single-file Lua bindings for Flecs using the LuaJIT FFI. The goal is to cover the core Flecs features for games
and expose native data directly. The bindings are intended for trusted code. Callers manage the lifetime of borrowed
pointers and component references. [Flecs](https://github.com/SanderMertens/flecs/) · [flecs-lua](https://github.com/flecs-hub/flecs-lua/)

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
`flecs.h` and define `flecs_EXPORTS`, probably unless you use Flecs as a DLL, but I haven't tested this.
The test executable builds Flecs with `FLECS_SOFT_ASSERT`. Running `ecs.lua` returns the module table.

`world:new_struct(name, body)` returns the component ID and LuaJIT ctype. It passes the body to `ffi.cdef()` and
Flecs' `ecs_meta_from_desc()`. Flecs supports pointers, fixed-size arrays and named nested types. For declarations
outside Flecs' C parser, pass `{ reflection = '{ ... }' }` with an equivalent member layout, or use
`{ reflection = false }` to register just the native size and alignment. Reflected components support `tostring(value)`.
LuaJIT shares type names across worlds. Use `{ c_name = 'MyUniqueType' }` to choose a specific typedef name when
another component needs to refer to it. Ordinary registrations use the component name when that typedef is available.

`world:get()` and `world:singleton_get()` return live references for Lua-defined structs and `void*` for unbound
native component data. Missing data and tags return `nil`. `world:set()` and `world:singleton_set()` accept typed
table initializers and any source memory LuaJIT can pass to Flecs. Use the ctype returned by `new_struct()` to copy a
reference into an independent value. `world:info()` returns Flecs' live `const ecs_world_info_t*`.

`ecs.init()` returns an `ecs_world_t*` managed by LuaJIT. `world:query(expr, { cached = 'auto' })` returns an
`ecs_query_t*` and its entity ID, or `nil` as the second result for an anonymous query. Use
`query:each(callback)` to iterate and `query:fini()` to release it early.
Query callbacks can yield. Queries and systems accept `'default'`, `'auto'`, `'all'`, and `'none'` for `cached`.
Worlds are garbage-collected. Each live query keeps its world reachable. When the world is collected, its systems
and their callbacks are released with it. If a system callback captures its world or a query on that world, delete
the system to break the reference cycle.

`world:system(expr, { cached = 'auto' }):each(callback)` registers an `OnUpdate` system and returns its entity ID.
Use `world:progress(dt)` to run a frame, `world:run(system, dt)` to run one system, or
`world:run_pipeline(pipeline, dt)` to run a pipeline. System callbacks can iterate existing queries on the same
world, and both callbacks must finish without yielding. An error stops that system's remaining rows, and the
execution call throws one line per failed system after the other systems run.
Use `world:delete(system)` to remove a system early.

Both forms of `:each(callback, { include_entities = true })` pass the entity ID before the component arguments.
Each row receives typed references to Flecs storage. Missing or unbound fields are `nil`. Shared fields point to the
source entity. Writes take effect immediately, including when a callback later raises an error. Access modifiers such
as `[in]` still inform Flecs scheduling. Lua code is responsible for respecting them and any Flecs ownership rules for
members such as strings. Copy values you need to keep before the world changes the underlying storage.

`world:stats()` records a measurement in a raw `ecs_world_stats_t`. Pass the same value back to `world:stats(stats)`
to record another measurement in place. The latest FPS average is `stats.performance.fps.gauge.avg[stats.t]`.

`world:script_run(name, code, options)` runs FlecsScript. All arguments are optional! Though running an empty script is not
very useful. `options` is an optional table containing the booleans `ir` and `skip_unknown`. Refer to the Flecs'
documentation for `ecs_script_eval_desc_t`.

## Configuration

When running `tools/preprocess.sh`, any arguments you pass will be forwarded to `cc`. Therefore, you are able to
customize Flecs' macros. Notably, you can customize `ecs_float_t` and `ecs_ftime_t` to use double precision, for
example with `./tools/preprocess.sh -Decs_ftime_t=double -Decs_float_t=double`. You MUST make sure to preprocess and
compile `flecs.c` with the same definitions, otherwise chaos will ensue!

## TODO
- Allow for custom `ecs_os_api_t`.
