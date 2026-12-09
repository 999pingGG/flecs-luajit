local ecs = select(1, ...)

local world = ecs.init()
assert(require('ffi').istype('ecs_world_t*', world))
assert(not pcall(function () world.custom_field = true end))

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
assert(world:get(entity, translation).x == 999, 'Component writes must update native storage.')
t.y = 117
local second_entity = world:new()
world:set(second_entity, translation, t)
t = world:get(second_entity, translation)
assert(t.x == 999 and t.y == 117 and t.z == 3, 'Setting from a component reference failed.')

do
  local native_component = assert(world:lookup_symbol('u32'))
  assert(world:get(entity, native_component) == nil, 'An absent native component should return nil.')
  world:add(entity, native_component)
  assert(world:has(entity, native_component), 'Expected the native component to be present.')
  assert(require('ffi').istype('void*', world:get(entity, native_component)))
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

do
  local ffi = require 'ffi'
  local inner = world2:new_struct('RawInner', '{ int value; }')
  local component, ctype = world2:new_struct('RawFields', [[{
    int *ptr;
    uint8_t bytes[4];
    RawInner nested;
  }]])
  assert(inner and ffi.typeof('RawFields') == ctype)
  local entity = world2:new()
  local target = ffi.new('int[1]', 42)
  local data = ffi.new('RawFields[1]', {{ptr = target, bytes = {1, 2, 3, 4}, nested = {value = 7}}})
  world2:set(entity, component, data)
  world2:query('RawFields'):each(function (value)
    assert(ffi.cast('RawFields*', value) == ffi.cast('RawFields*', world2:get(entity, component)))
    assert(value.ptr == ffi.cast('int*', target) and value.ptr[0] == 42)
    value.bytes[1] = 9
    value.nested.value = 11
  end)
  local value = world2:get(entity, component)
  assert(value.bytes[1] == 9 and value.nested.value == 11)

  local raw = world2:new_struct('RawDeclarators', '{ int x, y; }', { reflection = false })
  world2:set(entity, raw, { x = 1, y = 2 })
  assert(world2:get(entity, raw).y == 2)
  local alternate = world2:new_struct('AlternateReflection', '{ int x, y; }', {
    reflection = '{ int x; int y; }',
  })
  world2:set(entity, alternate, { x = 1, y = 2 })
  assert(tostring(world2:get(entity, alternate)) == '{x: 1, y: 2}')
end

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
  local moving = query_world:new_tag('Moving')
  query_world:add(query_world:new(), moving)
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
  local rows = 0
  query:each(function () rows = rows + 1 end)
  assert(rows == 1)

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
  local rows = 0
  query:each(function (entity, source, value, result)
    rows = rows + 1
    assert(value == world:get(entity, counter), 'Expected a reference to this entity component.')
    value.value = value.value + source.value
    source.value = source.value + 1
    assert(not pcall(world.add, world, entity, extra))
    assert(not pcall(world.delete, world, entity))
    if entity == second then
      result.value = value.value * 2
    else
      assert(result == nil)
    end
  end, { include_entities = true })
  assert(rows == 2 and world:get(second, output).value == 10)
  assert(world:get(first, input).value == 3 and world:get(second, input).value == 3)
  assert(world:get(first, counter).value == 5 and world:get(second, counter).value == 5)
  world:add(first, extra)

  local owner = world:new('Owner')
  world:set(owner, input, { value = 7 })
  world:query('Counter, Input(Owner)'):each(function (value, shared)
    value.value = value.value + 1
    shared.value = shared.value + 1
  end)
  assert(world:get(first, counter).value == 6 and world:get(owner, input).value == 9)
  world:query('Counter, [inout] Input(Owner)'):each(function (_, shared)
    shared.value = shared.value + 1
  end)
  assert(world:get(owner, input).value == 11)

  local marker = {}
  local ok, err = pcall(query.each, query, function (_, value)
    value.value = 100
    error(marker)
  end)
  assert(not ok and err == marker)
  assert(world:get(first, counter).value == 100 or world:get(second, counter).value == 100)
  world:remove(first, extra)

  local single = world:query('Counter, Output')
  local resumed = coroutine.create(function ()
    single:each(function (value)
      value.value = 8
      coroutine.yield()
    end)
  end)
  assert(coroutine.resume(resumed))
  assert(world:get(second, counter).value == 8)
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
  assert(world:get(first, counter).value == 200 or world:get(second, counter).value == 200)
  world:add(first, extra)
end

do
  local world = ecs.init()
  local ffi = require 'ffi'
  local external = world:new_array('QueryExternal', world:lookup_symbol('i32'), 1)
  local derived = world:new_struct('QueryLocal', '{ int value; int extra; }')
  local marker = world:new_struct('QueryMarker', '{ int marker; }')
  world:add(external, assert(world:lookup('flecs.core.Inheritable')))
  world:add_is_a(derived, external)
  local plain, first, second = world:new(), world:new(), world:new()
  world:set(plain, external, ffi.new('int[1]', 7))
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
  assert(w:get(first, value).value == 999 or w:get(second, value).value == 999)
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
  w:delete(native)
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
  assert(w:get(first, value).value == 100 or w:get(second, value).value == 100)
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
    local entity = w:new()
    w:add(entity, tag)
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

do
  local ffi = require 'ffi'
  local w = ecs.init()
  local info = w:info()
  assert(ffi.istype('const ecs_world_info_t*', info))
  w:set_time_scale(0.5)
  assert(info.time_scale == 0.5 and tostring(info):find('Last component id:', 1, true))

  local stats = w:stats()
  assert(ffi.istype('ecs_world_stats_t', stats))
  local initial_count = stats.entities.count.gauge.avg[stats.t]
  local snapshot = ffi.new('ecs_world_stats_t', stats)
  assert(tostring(stats):find('Entities count:', 1, true))
  for _ = 1, 60 do
    w:new()
    assert(rawequal(w:stats(stats), stats))
  end
  assert(stats.t == snapshot.t)
  for i = 0, 59 do
    assert(stats.entities.count.gauge.avg[(stats.t - i) % 60] == initial_count + 60 - i)
  end
  assert(snapshot.entities.count.gauge.avg[snapshot.t] == initial_count)
end

do
  local ffi = require 'ffi'
  local w = ecs.init()
  local sparse = w:new_struct('SparseData', '{ int value; }')
  local target = w:new_tag('PairTarget')
  local pair = w.pair(sparse, target)
  local standalone, paired = w:new(), w:new()
  w:add(sparse, assert(w:lookup('flecs.core.Sparse')))
  w:set(standalone, sparse, { value = 1 })
  w:set(paired, pair, { value = 2 })
  local native = w:query('SparseData')
  assert(ffi.istype('ecs_query_t*', native) and native.field_count == 1)
  native:each(function (value) value.value = value.value + 10 end)
  w:query('(SparseData, PairTarget)'):each(function (value) value.value = value.value + 20 end)
  assert(w:get(standalone, sparse).value == 11 and w:get(paired, pair).value == 22)

  local cached, cached_entity = w:query('PairTarget', { cached = 'all' })
  w:delete(cached_entity)
  assert(not pcall(cached.each, cached, function () end))
  cached:fini()
  native:fini()
  assert(not pcall(native.each, native, function () end))
  assert(not pcall(function () return w.fini end))
end

print 'All functional tests passed successfully!'
