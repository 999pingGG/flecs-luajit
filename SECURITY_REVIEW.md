# ecs.lua security review

Reviewed the full public API in `src/ecs.lua`, its generated declarations, and
the relevant native implementations in the vendored Flecs source. Threat model:
untrusted Lua receives the returned `ecs` table and safe basic Lua operations;
it has no `ffi`, `require`, `debug`, environment access, filesystem, or network
APIs. Resource exhaustion is excluded.

All vulnerabilities confirmed in this review have been fixed and covered by
regression assertions. This is not a proof that the entire native API is safe
for hostile scripts; the remaining scope limits are described below. No
arbitrary-address memory access, external executable, network connection, or
destructive payload was executed.

## Fixed: native arrays and pointers in diagnostics

Originally `world:stats()` returned an `ecs_world_stats_t` containing native
arrays, and `world:info()` returned a native pointer. LuaJIT permits pointer
arithmetic and unchecked indexing on these values even without access to the
`ffi` module. Returning `info[0]` instead still returns a struct reference and
exposes its `name_prefix` pointer. These semantics are documented in
[LuaJIT FFI semantics](https://luajit.org/ext_ffi_semantics.html).

Both methods now return Lua table snapshots. All stats arrays are copied into
zero-based Lua tables; `name_prefix` becomes a Lua string when non-null. Integer
IDs/counters retain their exact 64-bit scalar representation. Existing field
paths and `tostring()` output are preserved. The gauge and counter-rate views
share the same Lua table, mirroring that part of the native union.

The tradeoff is additional Lua allocation and copying per stats request. These
are snapshots, not live references to the world.

## Fixed (critical): descriptor objects control the C declaration

The original `filter_unsafe_constructs` and `substitute_types` called `description:match` and
`description:gsub` without first requiring a string. A Lua table can implement
these methods, report no forbidden patterns, and supply different definitions
to Flecs and `ffi.cdef`.

The probes give Flecs a one-field `u64` layout and give LuaJIT a same-sized
pointer or function-pointer layout. `set()` and `get()` then return a usable
native pointer or callable function pointer to the sandbox. The pointer probe
only reads the first byte of its own retained string. The function-pointer
probe only invokes its own Lua callback, which sets a boolean.

The implementation now rejects non-string descriptors before invoking any
methods and parses only nonempty scalar field declarations. It generates an
anonymous LuaJIT struct from validated tokens and registers the same fields
with `ecs_struct_init`, using fixed primitive IDs. No user declaration is sent
to `ffi.cdef`. Size, alignment, field count, field types, and offsets are checked
against Flecs before the component is published. Empty, duplicate, malformed,
and oversized field lists are rejected before registration.

## Fixed (critical): aliases defeat the pointer/string type blacklist

The bare `{ ecs_string_t text; }` probe originally failed because Flecs registers
the primitive with the symbol `string`. That failure was not a confirmed bypass.
However, the exposed API supplies the missing step:

```lua
world:set_alias(world:lookup_symbol('string'), 'ecs_string_t')
local component = world:new_struct('ReviewStringAlias', '{ ecs_string_t text; }')
```

This successfully registered a native `char *` field while passing the old
blacklist. The harmless reproduction default-constructed the component and
confirmed that `get()` returned a null pointer cdata field; it never dereferenced
that null pointer.

Once pointer-bearing types are accepted, `get()`'s struct copy is shallow:
pointees and their lifetimes are not isolated. Pointer indexing can access native
memory, and retaining pointers past component deletion can leave dangling values.
Those harmful operations were not executed.

The scalar type allowlist now excludes pointers, arrays, callbacks, and nested
types, including typedefs that hide those constructs. Primitive type IDs come
from native constants; editable names and aliases are not consulted. A regression
also aliases the supported spelling `uint8_t` to string and verifies that a field
using that spelling remains an ordinary one-byte integer.

## Fixed (high): set() accepts an unchecked source buffer

Originally `set()` constructed a typed value only for Lua tables. Every other
truthy value was passed directly as the native `const void *` source, together
with the destination component's size, without a source type or length check.

The harmless probe writes the four-byte string `ABCD` into a four-byte component
and reads back its byte fields. A shorter string, smaller unrelated cdata, or
invalid pointer could cause an over-read or crash. The vendored `ecs_set_id`
copies `size` bytes; its destination checks do not establish the source's bounds.
No short-buffer or invalid-address payload was executed.

`set()` now constructs an owned component value from a table initializer, or
requires exact equality between the incoming cdata type and the component's
struct type. It rejects strings, pointers, arrays, and unrelated cdata before
the native call. This deliberately does not use `ffi.istype`, whose compatibility
rules are broader than exact value-type equality. Native size and alignment are
checked before `get()`, `set()`, and serialization; failed serialization is
reported before converting a null string pointer. Singleton setters use the same
validation.

## Scope and verification

`src/tests.lua` runs the security section in a restricted Lua environment. The
previous diagnostic probes are now regression assertions that fail the process
if an unsafe operation succeeds. They also verify intended error messages,
that descriptor callbacks are never invoked, that rejected descriptors leave
no registered component, and that rejected setters leave existing values intact.
Positive tests exercise the full scalar type set, exact component round trips,
field-name preservation, and the maximum 32-field layout. Trusted fixtures
separately verify rejection of fully sized compatible pointers and arrays, using
only live owned buffers. Functional and security regressions pass in both Debug
and Release builds.

The review establishes native-memory/native-call capabilities, not a demonstrated
reverse shell or Win32 process-launch chain. Native Flecs was inspected where
needed to understand these bindings, not exhaustively audited.

The public world object also remains native cdata, and world methods carry
unrestricted authority over their world. A production sandbox boundary should
use a Lua handle with privately retained native state, validate receiver/entity
ownership, and restrict accessible entities if the world contains host-owned
data. Passing only `ecs.init`/`ecs.mini` currently creates new worlds; this review
does not claim ordinary entity enumeration alone accesses other worlds.

Separate non-security defects noticed during review: `ecs_entity_t_hi` uses
`ffi.rshift` (not a supplied FFI operation) and truncates to 32 bits before the
shift; `ECS_HAS_RELATION` omits the argument to `ECS_PAIR_FIRST`. These were not
changed as part of the snapshot fix.
