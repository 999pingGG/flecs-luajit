# Audit: exposing an owned, flat scalar-only LuaJIT struct

## Conclusion

For the ordinary scalar types used by this binding, I found no built-in operation
that lets sandboxed code turn an owned struct value into a pointer, index outside
it, change its CType, or call native code. With a correctly initialized value,
trusted type definition, safe metamethods, and the restricted standard-library
environment described below, returning the value is a defensible design.

This is a conditional source-review conclusion, supported by executable probes;
it is not a proof of the correctness of every LuaJIT optimization or an upstream
sandbox guarantee. There is also a confirmed information disclosure: the ordinary
string library's LuaJIT `%p` extension reveals the object's address, bypassing
`__tostring`. If hiding native addresses is a requirement, that library entry
needs filtering regardless of the struct metatable.

## Exact scope

The object is a genuine owned `ffi.new(ctype)`/`ctype(...)` allocation, not a
borrowed `struct &`, pointer, or array. Its layout contains only ordinary `bool`,
`char`, signed/unsigned 8/16/32/64-bit integers, `float`, and `double`. There are
no references, pointer typedefs, arrays, nested aggregates, vectors, flexible
tails, or bitfields. Enum, complex, unusual packed/extended scalar declarations,
and arbitrary user-supplied C definitions are outside the dynamic test fixture.

The sandbox receives basic Lua operations and the string, table, math, and
coroutine libraries. It receives no FFI, JIT/internal/reflection APIs, bit library,
string buffers, debug access, package/require, environment access, OS/I/O access,
or unsafe code loaders. Host functions must not expose implicit raw-buffer or
pointer conversions. All attached metamethods, including finalizers and iterator
methods, are assumed safe. Resource exhaustion is excluded.

## Source review

The reviewed implementation is the upstream `v2.1` branch. Source links below
are branch references, not an independently verified source-to-binary match for
the DLL. Runtime probes identify the actual local binary separately.

### Indexing cannot select an arbitrary address

`lj_cdata_index` starts from the owned object's payload. Numeric keys reach
pointer-offset arithmetic only for pointer/array-like types. An ordinary struct
does not pass that test, including with a 64-bit cdata key. String keys resolve
declared field metadata before computing an offset; unresolved accesses fall
back to the assumed-safe metamethods or raise errors.
[Implementation](https://github.com/LuaJIT/LuaJIT/blob/v2.1/src/lj_cdata.c#L100-L193)

The field-name lookup uses interned Lua string identity, not a C prefix comparison.
Embedded NULs and names such as `i32\0suffix` do not match `i32`.
[Implementation](https://github.com/LuaJIT/LuaJIT/blob/v2.1/src/lj_ctype.c#L242-L268)

### Reads and writes preserve the restricted value set

Small integer/boolean/floating fields become ordinary Lua values. A 64-bit
integer read allocates and copies a separate scalar cdata value; it does not
borrow the field's address. Numeric writes convert into the declared field size.
Pointer/array-to-integer conversion requires an explicit cast, and struct-to-
numeric conversion is rejected. This provides no cast or reinterpretation tool
to a sandbox that cannot access FFI.
[Implementation](https://github.com/LuaJIT/LuaJIT/blob/v2.1/src/lj_cconv.c)

### Arithmetic and calls do not create a pointer capability

Struct arithmetic is not pointer arithmetic: the relevant paths require numeric
or pointer/array types. Extracted 64-bit integers support numeric arithmetic;
they do not thereby acquire pointer semantics. The reviewed integer division
and modulo helpers also explicitly handle zero divisors and the signed minimum
divided by minus one; no native division-fault payload was executed.
[Implementation](https://github.com/LuaJIT/LuaJIT/blob/v2.1/src/lj_carith.c)

Calling cdata checks for a function type before reading a native call target.
An ordinary struct fails that check; a safe `__call` is the only permitted
fallback under these assumptions.
[Implementation](https://github.com/LuaJIT/LuaJIT/blob/v2.1/src/lj_ccall.c#L1145-L1182)

### The JIT retains type and field checks

The recorder specializes cdata accesses to a CType ID, admits numeric indexing
only for pointer/array-like types, and guards the field-name string for struct
access. Scalar loads produce numeric values or independent integer boxes.
This review did not prove all subsequent optimizer/backend transformations.
[Implementation](https://github.com/LuaJIT/LuaJIT/blob/v2.1/src/lj_crecord.c)

### Standard library operations do not expose a constructor or mutable metatable

`tonumber` accepts numeric/complex cdata, not structs. Raw table operations and
`setmetatable` require Lua tables. Using a struct as a table key only gives an
identity key. No operation examined returns its CType constructor or FFI module.
[Implementation](https://github.com/LuaJIT/LuaJIT/blob/v2.1/src/lib_base.c)

LuaJIT already protects the generic cdata metatable with the string `"ffi"`.
The fixture's metatype `__metatable = false` does not change that result, prevent
declared-field writes, or provide bounds checking. Struct field metadata and the
unavailable FFI/debug APIs provide the relevant constraints.
[Implementation](https://github.com/LuaJIT/LuaJIT/blob/v2.1/src/lib_ffi.c#L311-L335)

## Confirmed address disclosure

With an intentionally harmless `__tostring` returning a constant:

```lua
tostring(value)                -- "owned scalar audit value"
string.format('%s', value)     -- "owned scalar audit value"
string.format('%q', value)     -- quoted safe string
string.format('%p', value)     -- native address
```

`%p` directly calls the object-pointer formatter; cdata objects yield the address
of their payload. It does not consult the struct's `__tostring`. This confirms a
heap-address leak, not a native pointer object or an arbitrary-memory read.
Ordinary Lua tables/functions also have address-formatting behavior, so this
concern extends beyond the ECS library.
[Formatter](https://github.com/LuaJIT/LuaJIT/blob/v2.1/src/lj_strfmt.c#L401-L444),
[object pointer](https://github.com/LuaJIT/LuaJIT/blob/v2.1/src/lj_obj.c#L32-L46)

## Initialization and host-side conditions

Owned storage must actually contain initialized values. In particular, the FFI
floating conversion code explicitly does not canonicalize raw NaN payloads and
asserts that the resulting Lua number has a valid representation. Do not expose
uninitialized native doubles or reinterpret arbitrary input bytes as floating
fields. The probes tested ordinary Lua NaN/infinity values; they deliberately
did not inject potentially dangerous raw NaN representations.
[Source warning](https://github.com/LuaJIT/LuaJIT/blob/v2.1/src/lj_cconv.c#L355-L398)

Every declared scalar is readable and normally writable. Returning a copy does
not hide a secret placed in a field. Valid scalar mutations also still require
application validation before the host uses them as entity IDs, counts, or other
native inputs. Padding bytes were not accessible through the operations examined.

The safe-metamethod assumption must hold after native state changes too. For
example, a serializer consulting a deleted component's metadata is a separate
host-side lifetime issue even though the copied struct itself remains alive.

## Reproducible harmless probes

The script is `tools/audit_owned_scalar_struct.lua`. Trusted setup creates the
type and controls JIT mode; the audited function gets only two owned values and
the restricted environment. It has no upvalue containing the FFI/type constructor.

Actual runtime: **LuaJIT 2.1.1792588164, Windows x64**. This is newer than the
`2.1.0-beta3` REPL version in the question; that older binary was not tested.
SHA-256 of `build/Debug/lua51.dll`:

```text
FF9B4146F4A45261B3C7A3CB77E40B252ECEC25DB6635C6FFA3FBA9FA857A335
```

Observed output:

```text
JIT OFF: 22256 checks passed; address disclosure=true; traces=0; audit traces=0
JIT ON: 22256 checks passed; address disclosure=true; traces=3; audit traces=2
64-bit scalar copy survives collection of its owner: confirmed
```

There are 256 checks outside the loop assertions and 22,000 repeated loop checks
per mode; these are not 22,256 independent attack techniques. A trace-event
listener confirms a successfully compiled trace starting in the audited function.
The matrix covers malformed keys, numeric/cdata keys, operators, call attempts,
raw/table APIs, rejected scalar conversions, value-copy independence, standard
string/math functions, scalar ranges, GC, and coroutine retention. Dynamic field
getters/setters are trained with a valid field name and then tested with numeric,
cdata, missing, and NUL-containing keys to exercise guard exits. All memory
accesses target live owned allocations and declared fields. No payload launching
a process, accessing a network, or dereferencing arbitrary/dangling memory ran.

To reproduce from the repository root in PowerShell:

```powershell
New-Item -ItemType Directory -Force build/owned-struct-audit | Out-Null
Set-Content build/owned-struct-audit/ecs.lua "return dofile('../../distr/ecs.lua')"
Set-Content build/owned-struct-audit/tests.lua "assert(loadfile('../../tools/audit_owned_scalar_struct.lua'))()"
Push-Location build/owned-struct-audit
try { ..\Debug\flecs_luajit.exe } finally { Pop-Location }
```

LuaJIT's documentation remains more conservative than this narrow assessment:
it recommends avoiding cdata in untrusted code except certain scalar types.
Consequently this design relies on reviewed implementation behavior, rather
than an explicit upstream promise that arbitrary struct cdata forms a secure
sandbox boundary. No comprehensive VM/JIT security certification is claimed.
[Official guidance](https://luajit.org/ext_ffi_semantics.html)
