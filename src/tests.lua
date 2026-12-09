local ecs = select(1, ...)

local world = ecs.init()

print('Hello, ' .. tostring(world))

print '*** World information ***'
print(world:info())
print '*************************'

print '*** World stats ***'
print(world:stats())
print '*******************'

world:dim(999)

local res = pcall(|| -> world:dim())
assert(not res)
print 'World:dim() success'

local entities = world:get_entities()
local alive = #entities.alive
local dead = #entities.dead

assert(alive > 0, 'Got unexpected alive entity count ' .. alive)
assert(dead == 0, 'Got unexpected dead entity count ' .. dead)

local entity = world:new()
local new_alive = #world:get_entities().alive
assert(new_alive == alive + 1, 'Unexpected alive entity count.')
assert(not world:name(entity), 'Unexpectedly got a name for an empty entity.')
print 'World:get_entities() success'

world:set_name(entity, 'First Test Entity')

local success = pcall(|| -> do entity = world:new(entity, 'First Test Entity') end)
assert(success, 'Attempt to make a new entity with the same ID and same name failed.')

local success = pcall(|| -> world:new(entity, 'First Test Entity New Name'))
assert(not success, 'Calling world:new() with an existing entity ID but different name succeeded.')

print 'World:new() success'

local table_with_tostring = setmetatable({}, {
  __tostring = function ()
    return 'Table with __tostring()'
  end
})

success = pcall(|| -> world:set_name(entity, table_with_tostring))
assert(
  not success,
  "Attempt to set an entity's name by passing a table with a __tostring() metamethod succeeded."
)
print 'Tricking world:set_name() failed successfully'

assert(new_alive == alive + 1, 'The alive entity count changed unexpectedly.')

assert(world:lookup 'First Test Entity' == entity, 'world:lookup() failed for entity.')
print 'World:lookup() success'

world:delete(entity)
new_alive = #world:get_entities().alive
assert(new_alive == alive, 'world:delete() failed.')
print 'World:delete() success'

local tag = world:new_tag 'tagname'
assert(tag, 'Failed to create tag.')
assert(world:new_tag 'tagname' == tag, 'Creating a tag with an existing tag name returned a different ID.')
assert(world:name(tag) == 'tagname', 'Got an unexpected name from the tag.')

assert(world:lookup 'tagname' == tag, 'world:lookup() failed for tag.')

print 'World:new_tag() success'

do
  local child = world:new()
  local parent = world:new()
  local pair = world.pair(tag, parent)
  assert(world.is_pair(pair) and world:pair_target(pair) == parent, 'Pair target did not round-trip.')

  world:add_child_of(child, parent)
  assert(world:parent(child) == parent, 'ChildOf did not encode the expected parent.')
  world:remove_child_of(child, parent)
  assert(world:parent(child) == 0, 'ChildOf removal failed.')
end

assert(world:new_enum('New Enum', '{ Element1, Element2, Element3 }'), 'Failed to create enum.')
print 'World:new_enum() success'

assert(
  world:new_bitmask('New Bitmask', '{ Element1 = 1, Element2 = 2, Element3 = 3 }'),
  'Failed to create bitmask.'
)
print 'World:new_bitmask() success'

assert(world:new_array('New Array', world:lookup_symbol('i32'), 100), 'Failed to create array.')
print 'World:new_array() success'

local translation = world:new_struct('Translation', '{ double x; double y; double z; }')
assert(translation, 'Failed to create struct.')
print 'World:new_struct() success'

assert(not pcall(|| -> world:new_alias()), 'Calling new_alias() without parameters succeeded.')
success = pcall(|| -> world:new_alias('non-existent component', 'SomeAlias'))
assert(not success, 'Calling new_alias() with non-existent component succeeded.')

world:new('NotAComponent')
success = pcall(|| -> world:new_alias('NotAComponent', 'SomeAlias'))
assert(not success,'Calling new_alias() with a non-component succeeded.')

world:new_alias('Translation', 'Position')
success = pcall(|| -> world:new_alias('Translation', 'Position'))
assert(not success, 'Calling new_alias() with an existing alias succeeded.')

print 'World:new_alias() success'

world:new_prefab()
world:new_prefab('Base Entity', 'Translation')

print 'World:new_prefab() success'

entity = world:new()
assert(world:get(entity, translation) == nil, 'An absent Lua-defined component should return nil.')
world:set(entity, translation, { 1, 2, 3 })
local t = world:get(entity, translation)
assert(t.x == 1 and t.y == 2 and t.z == 3, 'Setting a component failed.')

print 'World:set() success'

t.x = 999
assert(t.x == 999, 'A component copy assignment failed.')
t = world:get(entity, translation)
assert(t ~= 999, 'world:get() should not return a reference to the component, but a copy of it.')

t.y = 117
world:set(entity, translation, t)
t = world:get(entity, translation)
assert(t.x == 1 and t.y == 117 and t.z == 3, 'Setting a component failed.')

do
  local native_component = assert(world:lookup_symbol('u32'))
  assert(world:get(entity, native_component) == nil, 'An absent native component should return nil.')
  world:add(entity, native_component)
  assert(world:has(entity, native_component), 'Expected the native component to be present.')
  assert(world:get(entity, native_component) == nil, 'A component without a Lua binding should return nil.')
  world:remove(entity, native_component)

  world:add(entity, tag)
  assert(world:get(entity, tag) == nil, 'A tag has no component data.')
  world:remove(entity, tag)

  local deleted = world:new()
  world:set(deleted, translation, { 1, 2, 3 })
  world:delete(deleted)
  assert(world:get(deleted, translation) == nil, 'A deleted entity should return nil.')
end

print 'World:get() success'

local world2 = ecs.init()

assert(not world2:lookup 'New Enum', 'An enum from some world exists in another one.')
assert(not world2:lookup 'Translation', 'A struct from some world exists in another one.')

local translation2d = world2:new_struct('Translation', '{ float x; float y; }')
assert(translation2d, 'Failed to create struct with the same name in another world.')

local configuration = world2:new_struct('Configuration', '{ int fps_cap; float max_players; }')
world2:singleton_add(configuration)
assert(world2:has(configuration, configuration), "Singleton wasn't added to second world.")

print 'World:singleton_add() success'

success = pcall(|| -> world2:new_struct('Pointers', '{ char* CanIHazPointers; }'))
assert(not success, 'Creating a struct with pointer succeeded.')

success = pcall(|| -> world2:new_struct('Arrays', '{ char CanIHazArrays[10]; }'))
assert(not success, 'Creating a struct with array succeeded.')

assert(not pcall(|| -> world:new_struct('EmptyStruct', '{}')))
assert(not world:lookup('EmptyStruct'))

success = pcall(|| -> do
  world:new_struct('With Spaces', '{ int i; }\t\t')
  world:new_struct('123startsWithNumber', '{char      \t     a; \t\t}')
  world2:new_struct('---', '{          bool is_true; }')
end)
assert(not success, 'Creating a struct with invalid name succeeded.')

local mixed = world2:new_struct('MixedTypes', '{float foo;i32 bar;}')
entity = world2:new('Mixed entity')
world2:add(entity, mixed)
world2:set(entity, mixed, { foo = 123.456, bar = 12.84 })

local value = world2:get(entity, mixed)
assert(
  math.abs(value.foo - 123.456) < 0.00001 and value.bar == 12,
  'Got back incorrect component values: ' .. value.foo .. ', ' .. value.bar
)

print 'Misc tests with a second world succeeded.'

local monster_component = world:new_struct('MonsterComponent', [[{
  bool bool_field;
  char char_field;
  byte byte_field;
  u8 u8_field;
  uint8_t u8_field2;
  u16 u16_field;
  uint16_t u16_field2;
  u32 u32_field;
  uint32_t u32_field2;
  u64 u64_field;
  uint64_t u64_field2;
  i8 i8_field;
  int8_t i8_field2;
  i16 i16_field;
  int16_t i16_field2;
  i32 i32_field;
  int32_t i32_field2;
  int i32_field3;
  i64 i64_field;
  int64_t i64_field2;
  float float_field;
  double double_field;
}]])

world:singleton_add(monster_component)
world:singleton_get(monster_component)
world:singleton_remove(monster_component)
world:singleton_set(monster_component, {
  bool_field = true,
  char_field = 97, -- ASCII for "a". You have to specify chars as integers instead of strings.
  byte_field = 1,
  u8_field = 2,
  u8_field2 = 3,
  u16_field = 4,
  u16_field2 = 5,
  u32_field = 6,
  u32_field2 = 7,
  u64_field = 8,
  u64_field2 = 9,
  i8_field = 10,
  i8_field2 = 11,
  i16_field = 12,
  i16_field2 = 13,
  i32_field = 14,
  i32_field2 = 15,
  i32_field3 = 16,
  i64_field = 17,
  i64_field2 = 18,
  float_field = 11.11,
  double_field = 22.22,
})

print(world:singleton_get(monster_component))

print 'Tests with a monster component succeeded.'

local velocity = world:new_struct('Velocity', '{ double x; double y; double z; }')

entities = {}
for i = 1, 10 do
  local particle = world:new('Particle #' .. i)
  world:add(particle, translation)
  world:add(particle, velocity)
  table.insert(entities, particle)
  local name = world:name(entities[i])
  assert(name == 'Particle #' .. i)
  assert(tostring(world:get(entities[i], translation)) == '{x: 0, y: 0, z: 0}')
  assert(tostring(world:get(entities[i], velocity)) == '{x: 0, y: 0, z: 0}')
  print(name .. ' has translation and velocity')
end

do
  local query_world = ecs.init()
  query_world:new_tag('Moving')
  local query, query_entity = query_world:query('Moving', { cached = 'all' })
  assert(query_entity and query_world:is_alive(query_entity))
  do
    local anonymous, anonymous_entity = query_world:query('Moving', { cached = 'none' })
    assert(anonymous and anonymous_entity == nil)
  end
  local refs = setmetatable({ world = query_world, query = query }, { __mode = 'v' })
  query_world = nil
  collectgarbage()
  assert(refs.world, 'A live query must keep its world alive.')
  assert(not pcall(|| -> query.hello))

  query_world = ecs.init()
  local specs = query_world:new_struct('Specs', '{ int megacraps; int terafarts; }')
  local animal = query_world:new_struct('Animal', '{ float length; float weight; }')
  for i = 0, 10 do
    const entity = query_world:new()
    query_world:set(entity, specs, { megacraps = i * 5, terafarts = i * 2 })
    if math.random() < 0.5 then
      query_world:set(entity, animal, { length = math.random() * 20, weight = math.random() * 50 })
    end
  end
  query = query_world:query('Specs, Animal')
  query:each(function (entity, specs, animal)
    print('Entity #' .. tostring(entity) .. ' produces ' .. specs.megacraps .. ' megacraps every ' .. specs.terafarts .. ' terafarts.')
    print(specs, animal)
  end, { include_entities = true })

  query = nil
  collectgarbage()
  collectgarbage()
  collectgarbage()
  assert(not refs.query and not refs.world, 'The query and its world must be collectible.')
end

do
  local world = ecs.init()
  local input = world:new_struct('Input', '{ int value; }')
  local counter = world:new_struct('Counter', '{ int value; }')
  local output = world:new_struct('Output', '{ int value; }')
  local extra = world:new_tag('Extra')
  local first, second = world:new(), world:new()
  for _, entity in ipairs({ first, second }) do
    world:set(entity, input, { value = 2 })
    world:set(entity, counter, { value = 3 })
  end
  world:set(second, output, { value = 99 })

  local query = world:query('[in] Input, [inout] Counter, [out] ?Output', { cached = 'none' })
  local buffer, rows = nil, 0
  query:each(function (entity, source, value, result)
    assert(buffer == nil or rawequal(buffer, value), 'Each row must reuse the same component buffer.')
    buffer, rows = value, rows + 1
    value.value = value.value + source.value
    source.value = 0
    assert(not pcall(world.add, world, entity, extra))
    assert(not pcall(world.delete, world, entity))
    if entity == second then
      result.value = value.value * 2
    else
      assert(result == nil)
    end
  end, { include_entities = true })
  assert(rows == 2 and world:get(second, output).value == 10)
  assert(world:get(first, input).value == 2 and world:get(second, input).value == 2)
  assert(world:get(first, counter).value == 5 and world:get(second, counter).value == 5)
  world:add(first, extra)

  local owner = world:new('Owner')
  world:set(owner, input, { value = 7 })
  world:query('Counter, Input(Owner)'):each(function (value, shared)
    value.value = value.value + 1
    shared.value = 0
  end)
  assert(world:get(first, counter).value == 6 and world:get(owner, input).value == 7)
  world:query('Counter, [inout] Input(Owner)'):each(function (_, shared)
    shared.value = shared.value + 1
  end)
  assert(world:get(owner, input).value == 9)

  local marker = {}
  local ok, err = pcall(query.each, query, function (_, value)
    value.value = 100
    error(marker)
  end)
  assert(not ok and err == marker and world:get(first, counter).value == 6)
  world:remove(first, extra)

  local single = world:query('Counter, Output')
  local resumed = coroutine.create(function ()
    single:each(function (value)
      value.value = 8
      coroutine.yield()
    end)
  end)
  assert(coroutine.resume(resumed))
  assert(world:get(second, counter).value == 6)
  assert(coroutine.resume(resumed) and coroutine.status(resumed) == 'dead')
  assert(world:get(second, counter).value == 8)
  world:add(second, extra)

  local co = coroutine.create(function ()
    query:each(function (_, value)
      value.value = 200
      coroutine.yield()
    end)
  end)
  assert(coroutine.resume(co))
  assert(not pcall(world.delete, world, first))
  assert(ecs.init():new())
  co = nil
  collectgarbage()
  collectgarbage()
  assert(world:get(first, counter).value == 6 and world:get(second, counter).value == 8)
  world:add(first, extra)
end

do
  local world = ecs.init()
  local ffi = require 'ffi'
  -- Use a native base to exercise query inheritance without inheriting reflected members.
  local external = world:new('QueryExternal')
  local desc = ffi.new('ecs_component_desc_t', { entity = external, type = { size = 4, alignment = 4 } })
  assert(ffi.C.ecs_component_init(world, desc) == external)
  local derived = world:new_struct('QueryLocal', '{ int value; int extra; }')
  local marker = world:new_struct('QueryMarker', '{ int marker; }')
  world:add(external, assert(world:lookup('flecs.core.Inheritable')))
  world:add_is_a(derived, external)
  local plain, first, second = world:new(), world:new(), world:new()
  ffi.C.ecs_set_id(world, plain, external, 4, ffi.new('int[1]', 7))
  world:set(first, derived, { value = 8, extra = 2 })
  world:set(second, derived, { value = 9, extra = 3 })
  world:set(plain, marker, { marker = 20 })
  world:set(first, marker, { marker = 30 })
  world:set(second, marker, { marker = 40 })

  local rows = 0
  world:query('[inout] QueryExternal, [in] QueryMarker'):each(function (entity, value, marker_value)
    assert(marker_value ~= nil, 'An unavailable data field must keep its callback slot.')
    if entity == plain then
      assert(value == nil and marker_value.marker == 20)
    else
      assert(marker_value.marker == (entity == first and 30 or 40))
      value.value = value.value + 10
      value.extra = value.extra + 20
    end
    rows = rows + 1
  end, { include_entities = true })
  assert(rows == 3)
  assert(world:get(first, derived).value == 18 and world:get(first, derived).extra == 22)
  assert(world:get(second, derived).value == 19 and world:get(second, derived).extra == 23)

  local success, message = pcall(|| -> world:query(nil, { nonexistent = 'XD' }))
  assert(not success and message == 'Unknown option "nonexistent"')
end

do
  local w = ecs.init()
  local ffi = require 'ffi'
  local value = w:new_struct('SystemValue', '{ int value; }')
  local extra = w:new_tag('SystemExtra')
  local parent = w:new()
  local calls = 0
  local update = w:system('[inout] SystemValue', { cached = 'all' }):each(function (entity, component)
    assert(w:is_alive(entity))
    component.value = component.value + 1
    calls = calls + 1
  end, { include_entities = true })
  assert(w:is_alive(update))
  for _ = 1, 100 do
    assert(w:progress(0.1))
  end
  assert(calls == 0)
  local first, second = w:new(), w:new()
  w:set(first, value, { value = 10 })
  w:set(second, value, { value = 20 })
  w:add(second, extra)
  assert(w:progress(0.1) and calls == 2)
  assert(w:run(update, 0.1) == 0 and calls == 4)
  w:run_pipeline(w:get_pipeline(), 0.1)
  assert(calls == 6 and w:get(first, value).value == 13 and w:get(second, value).value == 23)
  w:set_pipeline(w:get_pipeline())
  w:set_time_scale(0.5)
  assert(w:info().time_scale == 0.5)
  w:reset_clock()

  local throwing_calls, yielding_calls = 0, 0
  local throwing = w:system('SystemValue'):each(function (component)
    throwing_calls = throwing_calls + 1
    component.value = 999
    error('system error\nmore detail', 0)
  end)
  local yielding = w:system('SystemValue'):each(function ()
    yielding_calls = yielding_calls + 1
    coroutine.yield()
  end)
  local surviving_calls = 0
  local survivor = w:system('SystemValue'):each(function ()
    surviving_calls = surviving_calls + 1
  end)
  local ok, err = pcall(w.run, w, throwing, 0.1)
  assert(not ok and err == 'system error more detail' and throwing_calls == 1)
  assert(w:get(first, value).value == 13 and w:get(second, value).value == 23)
  ok, err = pcall(w.progress, w, 0.1)
  assert(not ok and err:find('system error more detail', 1, true))
  assert(err:find('attempt to yield across C-call boundary', 1, true))
  local _, lines = err:gsub('\n', '\n')
  assert(lines == 1 and throwing_calls == 2 and yielding_calls == 1 and surviving_calls == 2)
  local thread = coroutine.create(function ()
    return pcall(w.run, w, yielding, 0.1)
  end)
  local resumed, executed, yield_error = coroutine.resume(thread)
  assert(resumed and not executed and coroutine.status(thread) == 'dead')
  assert(yield_error:find('attempt to yield across C-call boundary', 1, true))
  w:delete({ throwing, yielding })
  assert(not pcall(w.run, w, throwing))
  assert(w:progress(0.1) and surviving_calls == 4)

  local formatted = false
  local object_error = w:system('SystemValue'):each(function ()
    error(setmetatable({}, { __tostring = function () formatted = true end }))
  end)
  ok, err = pcall(w.run, w, object_error, 0.1)
  assert(not ok and err == 'Non-string system callback error.' and not formatted)
  w:delete(object_error)

  local refs = setmetatable({}, { __mode = 'v' })
  local function register(label)
    local callback = function () return label end
    refs[label] = callback
    return w:system('SystemValue'):each(callback)
  end
  local cleared, child, native = register('cleared'), register('child'), register('native')
  w:add_child_of(child, parent)
  collectgarbage()
  assert(refs.cleared and refs.child and refs.native)
  w:clear(cleared)
  w:delete_children(parent)
  ffi.C.ecs_delete(w, native)
  local replacement_calls = 0
  local replacement = w:system('SystemValue'):each(function ()
    replacement_calls = replacement_calls + 1
  end)
  assert(replacement ~= native and ffi.cast('uint32_t', replacement) == ffi.cast('uint32_t', native))
  w:progress(0.1)
  assert(replacement_calls == 2)
  w:delete(replacement)
  collectgarbage()
  assert(not refs.cleared and not refs.child and not refs.native)

  local cached_query, cached_entity = w:query('SystemValue', { cached = 'all' })
  assert(cached_query and w:is_alive(cached_entity))
  local collector = w:system('SystemValue'):each(function ()
    cached_query = nil
    collectgarbage()
    assert(w:is_alive(cached_entity))
  end)
  w:run(collector, 0.1)
  assert(not w:is_alive(cached_entity))
  w:delete(collector)

  assert(w:set_interval(update, 0.5) == update and w:get_interval(update) == 0.5)
  local filter = w:set_rate(nil, 2)
  assert(w:is_alive(filter))
  w:set_tick_source(survivor, filter)
  w:quit()
  assert(not w:progress(0.1))
  w:delete({ update, survivor })
end

do
  local w = ecs.init()
  local driver = w:new_tag('NestedDriver')
  local extra = w:new_tag('NestedExtra')
  local value = w:new_struct('NestedValue', '{ int value; }')
  w:add(w:new(), driver)
  local first, second = w:new(), w:new()
  w:set(first, value, { value = 5 })
  w:set(second, value, { value = 10 })
  w:add(second, extra)

  local query = w:query('[inout] NestedValue', { cached = 'all' })
  local system = w:system('NestedDriver'):each(function ()
    query:each(function (component)
      component.value = component.value + 1
      assert(not pcall(w.add, w, first, extra))
    end)
    local child = coroutine.create(function ()
      query:each(function () error('The child must never enter the query.') end)
    end)
    local ok, err = coroutine.resume(child)
    assert(not ok and err:find('Nested queries must run synchronously', 1, true))
    assert(coroutine.status(child) == 'dead')
  end)
  assert(w:progress(0.1))
  assert(w:run(system, 0.1) == 0)
  assert(w:get(first, value).value == 7 and w:get(second, value).value == 12)
  w:delete(system)

  local yielding = w:system('NestedDriver'):each(function ()
    query:each(function (component)
      component.value = 100
      coroutine.yield()
    end)
  end)
  local ok, err = pcall(w.run, w, yielding, 0.1)
  assert(not ok and err:find('attempt to yield across C-call boundary', 1, true))
  assert(w:get(first, value).value == 7 and w:get(second, value).value == 12)
  w:add(first, extra)
  local rows = 0
  query:each(function () rows = rows + 1 end)
  assert(rows == 2)
  w:delete(yielding)
end

do
  local refs = setmetatable({}, { __mode = 'v' })
  local function register()
    local w = ecs.init()
    local count = 0
    local tag = w:new_tag('SystemLifetime')
    w:add(w:new(), tag)
    local function callback()
      count = count + 1
    end
    w:system('SystemLifetime'):each(callback)
    refs.world, refs.callback = w, callback
    assert(w:progress(0.1) and count == 1)
  end
  register()
  collectgarbage()
  collectgarbage()
  assert(not refs.world and not refs.callback)
end

-- lol running a nameless, empty script is valid for Flecs
world:script_run()
assert(not pcall(|| -> world:script_run(nil, 'something')))
world:script_run(nil, [[
struct MaxSpeed(value: f32)

struct Position(x: f32, y: f32)

prefab SpaceShip {
  MaxSpeed: {value: 100}

  cockpit {
    Position: {x: -10, y: 0}
  }
}

my_spaceship : SpaceShip {
  Position: {x: 10, y: 20}
}
]])
assert(world:lookup 'MaxSpeed' > 0)
assert(world:lookup 'Position' > 0)
assert(world:lookup 'SpaceShip' > 0)
assert(world:lookup 'SpaceShip.cockpit' > 0)
const my_spaceship = world:lookup 'my_spaceship'
assert(my_spaceship > 0)
-- TODO: We need to get serialization data for components created out of this library.
--assert(world:get(my_spaceship, 'SpaceShip').x == 10)

assert(pcall(|| -> world:script_run('nameful_test', [[
someentt {
  UnknownComponent: { value: 42 }
  Position: { x: 1, y: 2, unknown_member: 3 }
}
]], { ir = true, skip_unknown = true })))

local success, message = pcall(|| -> world:script_run('🚀🗿🚨🚨🚨🚨🚨🚨🚨🚨', [[
someentt {}
someotherentt {}
error!!! {{
]], { ir = true, skip_unknown = true }))
assert(not success and message:sub(1, 43) == '🚀🗿🚨🚨🚨🚨🚨🚨🚨🚨:3:')

world:script_run(nil, nil, {})
success, message = pcall(|| -> world:script_run(nil, nil, { a = 1 }))
assert(not success and message == 'Unknown option "a"')

print 'Functional tests passed successfully!'

-- These tests receive only ecs and selected basic Lua functions. In particular,
-- the probe environment has no ffi, require, debug, io, os, or environment access.
local function security_tests(ecs)
  local world = ecs.init()

  -- Fixed vulnerabilities: these are regressions and must fail the test run if
  -- a native pointer/reference/array escapes from info() or stats() again.
  local info = world:info()
  assert(type(info) == 'table' and type(info.cmd) == 'table')
  assert(info.name_prefix == nil or type(info.name_prefix) == 'string')
  assert(getmetatable(info) == false)
  assert(not pcall(|| -> info + 1))
  local original_time_scale = info.time_scale
  info.time_scale = 123
  assert(world:info().time_scale == original_time_scale)
  local original_add_count = info.cmd.add_count
  info.cmd.add_count = -1
  assert(world:info().cmd.add_count == original_add_count)
  assert(tostring(info):find('Last component id:', 1, true))

  local stats = world:stats()
  assert(type(stats) == 'table' and getmetatable(stats) == false)
  local success, message = pcall(|| -> stats.update(world))
  assert(not success and message:find('Invalid stats object.', 1, true))

  assert(not stats:update())
  assert(type(stats) == 'table' and getmetatable(stats) == false)

  local snapshot = stats:snapshot()
  local groups, metrics = 0, 0
  local function check_samples(samples)
    assert(type(samples) == 'table')
    for i = 0, 59 do assert(type(samples[i]) == 'number') end
    assert(samples[-1] == nil and samples[60] == nil)
    assert(not pcall(|| -> samples + 0))
  end
  local function check_gauge(gauge)
    assert(type(gauge) == 'table')
    check_samples(gauge.avg)
    check_samples(gauge.min)
    check_samples(gauge.max)
  end
  for _, values in pairs(snapshot) do
    if type(values) == 'table' then
      groups = groups + 1
      for _, metric in pairs(values) do
        metrics = metrics + 1
        check_gauge(metric.gauge)
        check_gauge(metric.counter.rate)
        check_samples(metric.counter.value)
        assert(metric.gauge == metric.counter.rate)
      end
    end
  end
  assert(groups == 9 and metrics == 61)
  local sample = snapshot.entities.count.gauge.avg
  sample[0] = 123
  sample[60] = 456 -- Ordinary Lua table entry; no native memory access.
  assert(snapshot.entities.count.counter.rate.avg[0] == 123)
  assert(snapshot.entities.count.gauge.min[0] ~= 456)
  assert(stats:snapshot().entities.count.gauge.avg[60] == nil)
  assert(tostring(stats):find('Entities count:', 1, true))

  do
    local view = world:stats()
    local history = view.history
    local first = history[1]
    local initial_count = first.entities_count_avg
    assert(type(history) == 'table' and getmetatable(history) == nil and #history == 1)
    assert(type(first) == 'cdata' and view.t == nil and view.raw == nil)
    assert(not pcall(|| -> first + 1))
    assert(not pcall(|| -> first[0]))
    assert(not pcall(|| -> do first.entities_count_avg = {} end))

    for group, values in pairs(view:snapshot()) do
      for metric, value in pairs(values) do
        local prefix = group .. '_' .. metric
        assert(first[prefix .. '_avg'] == value.gauge.avg[1])
        assert(first[prefix .. '_min'] == value.gauge.min[1])
        assert(first[prefix .. '_max'] == value.gauge.max[1])
        assert(first[prefix .. '_value'] == value.counter.value[1])
      end
    end

    local foreign = world:stats().history[1]
    assert(foreign ~= first)
    first.entities_count_avg = -1
    assert(view:snapshot().entities.count.gauge.avg[1] == initial_count)
    for i = 1, 59 do
      world:new()
      view:update()
    end
    assert(#history == 60 and history[60] == first and first.entities_count_avg == -1)
    local previous = history[1]
    assert(previous.entities_count_avg == initial_count + 59)

    view.history = {}
    history[1] = world
    history[30] = nil
    history[60] = foreign
    world:new()
    view:update()
    assert(view.history == history and history[1] == first and history[2] == previous)
    assert(foreign.entities_count_avg == initial_count and history[61] == nil)
    for i = 1, 60 do
      assert(history[i].entities_count_avg == initial_count + 61 - i, 'Stats history did not wrap in order.')
    end
  end

  local function rejects(fn, message)
    local ok, err = pcall(fn)
    assert(not ok, 'Unsafe operation succeeded')
    assert(tostring(err):find(message, 1, true), 'Unexpected rejection: ' .. tostring(err))
  end

  -- Descriptor objects must be rejected before invoking attacker code, before
  -- registering a component, and before giving a declaration to LuaJIT.
  for _, declaration in pairs({'{ const char *ptr; }', '{ ecs_os_proc_t callback; }'}) do
    local calls = 0
    local description = {
      match = function() calls = calls + 1; return nil end,
      gsub = function()
        calls = calls + 1
        if calls == 1 then return '{ u64 ptr; }' end
        return declaration
      end,
    }
    rejects(function() world:new_struct('ReviewDescriptor', description) end, 'Expected a struct descriptor string.')
    assert(calls == 0 and world:lookup('ReviewDescriptor') == nil)
  end
  local name_called = false
  rejects(function()
    world:new_struct({match = function() name_called = true; return true end}, '{ u8 a; }')
  end, 'Expected a C identifier string.')
  assert(not name_called)

  world:set_alias(assert(world:lookup_symbol('string')), 'ecs_string_t')
  rejects(function() world:new_struct('ReviewStringAlias', '{ ecs_string_t text; }') end, 'Unsupported struct field type: ecs_string_t')
  assert(world:lookup('ReviewStringAlias') == nil)

  -- Literal type names cannot bypass the grammar using references, nested
  -- pointer-bearing structs, attributes, private fields, or extra declarations.
  local invalid_descriptions = {
    '{}', '{ }', '{ u64 a; u8 a; }', '{ char *ptr; }', '{ u64 &ref; }',
    '{ u8 array[1]; }', '{ ecs_os_proc_t callback; }', '{ EcsStruct nested; }',
    '{ uintptr_t ptr; }', '{ string text; }', '{ uptr ptr; }', '{ iptr ptr; }',
    '{ u8 a:1; }', '{ u8 a __attribute__((aligned(16))); }',
    '{ u8 a; ECS_PRIVATE u64 b; }', '{ u8 a; }; typedef uint64_t ReviewInjected;',
    '{ u8 a; } trailing', '{ u8 a; }\0', '{ u8 a }', '{ { u8 a; } nested; }',
    '{ u8 float; }',
  }
  for _, description in pairs(invalid_descriptions) do
    assert(not pcall(|| -> world:new_struct('ReviewInvalid', description)))
    assert(world:lookup('ReviewInvalid') == nil)
  end
  local too_many = '{'
  for i = 1, 33 do too_many = too_many .. 'u8 f' .. i .. ';' end
  rejects(function() world:new_struct('ReviewTooMany', too_many .. '}') end, 'Too many struct fields.')
  local maximum = '{'
  for i = 1, 32 do
    maximum = maximum .. 'u8 f' .. i .. ';'
  end
  local max_component = world:new_struct('ReviewMaximum', maximum .. '}')
  local max_entity = world:new()
  world:set(max_entity, max_component, {f1 = 1, f32 = 32})
  local max_value = world:get(max_entity, max_component)
  assert(max_value.f1 == 1 and max_value.f32 == 32 and max_value.f16 == 0)

  -- Aliasing a supported type spelling to string must not affect its layout.
  world:set_alias(assert(world:lookup_symbol('string')), 'uint8_t')
  local component = world:new_struct('ReviewRawBytes', '{ uint8_t a; u8 b; u8 c; u8 d; }')
  local entity = world:new()
  world:set(entity, component, {65, 66, 67, 68})
  local function unchanged()
    local copy = world:get(entity, component)
    assert(copy.a == 65 and copy.b == 66 and copy.c == 67 and copy.d == 68)
  end
  unchanged()

  local wrong_type = world:new_struct('ReviewWrongType', '{ u32 value; }')
  local other = world:new()
  world:set(other, wrong_type, {value = 123})
  local unrelated = world:get(other, wrong_type) -- Same byte size; safe source.
  for _, value in pairs({'ABCD', true, 1, entity, unrelated, function() end}) do
    rejects(function()
      world:set(entity, component, value)
    end, 'Expected a table initializer or a value of the exact component type.')
    unchanged()
  end

  local copy = world:get(entity, component)
  copy.a = 70
  world:set(entity, component, copy)
  assert(world:get(entity, component).a == 70)
  world:singleton_set(component, {1, 2, 3, 4})
  rejects(function()
    world:singleton_set(component, 'ABCD')
  end, 'Expected a table initializer or a value of the exact component type.')
  assert(world:singleton_get(component).a == 1)

  -- Primitive field names are identifiers, not type tokens to substitute.
  local names = world:new_struct('ReviewFieldNames', '{ u8 u64; i32 uint8_t; }')
  local named = world:new()
  world:set(named, names, { u64 = 7, uint8_t = 8 })
  local named_value = world:get(named, names)
  assert(named_value.u64 == 7 and named_value.uint8_t == 8)
  print('Security regression tests passed')
end

setfenv(security_tests, {
  assert = assert,
  pcall = pcall,
  type = type,
  tostring = tostring,
  print = print,
  getmetatable = getmetatable,
  pairs = pairs,
})
security_tests(ecs)

-- Trusted test fixtures: even compatible struct pointers and arrays must not
-- pass the exact-value check. These buffers are live and fully sized, so a
-- regression cannot cause a short-source read while running this test.
do
  local ffi = require 'ffi'
  local particle = entities[1]
  local copy = world:get(particle, translation)
  local struct = ffi.typeof(copy)
  local pointer = ffi.cast(ffi.typeof('$*', struct), copy)
  local array = ffi.new(ffi.typeof('$[1]', struct), {copy})
  for _, source in ipairs({pointer, array}) do
    local ok, err = pcall(|| -> world:set(particle, translation, source))
    assert(not ok and tostring(err):find('exact component type', 1, true))
  end
end
print 'All functional and security regression tests passed successfully!'
