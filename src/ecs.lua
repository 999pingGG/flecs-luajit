# 2
const ffi = require 'ffi'
const buffer = require 'string.buffer'
const table = table
const isyieldable = coroutine.isyieldable

const uint32_t = ffi.typeof 'uint32_t'
const uint64_t = ffi.typeof 'uint64_t'
const uint64_t_vla = ffi.typeof 'uint64_t[?]'
const ecs_entity_desc_t = ffi.typeof 'ecs_entity_desc_t'
const ecs_array_desc_t = ffi.typeof 'ecs_array_desc_t'
const ecs_component_desc_t = ffi.typeof 'ecs_component_desc_t'
const ecs_query_desc_t_vla = ffi.typeof 'ecs_query_desc_t[?]'
const ecs_system_desc_t_vla = ffi.typeof 'ecs_system_desc_t[?]'
const ecs_iter_t_vla = ffi.typeof 'ecs_iter_t[?]'
const ecs_script_eval_result_t_vla = ffi.typeof 'ecs_script_eval_result_t[?]'
const ecs_script_eval_desc_t_vla = ffi.typeof 'ecs_script_eval_desc_t[?]'

const function is_entity(entity)
  return type(entity) == 'cdata' and ffi.typeof(entity) == uint64_t
end

const function ecs_entity_t_lo(value)
  return ffi.cast(uint32_t, value)
end

const function ecs_entity_t_hi(value)
  return ffi.cast(uint32_t, value >> 32)
end

const function ecs_entity_t_comb(lo, hi)
  return (ffi.cast(uint64_t, hi) << 32) + ffi.cast(uint32_t, lo)
end

const function ecs_pair(rel, tgt)
  return ffi.C.ECS_PAIR | ecs_entity_t_comb(tgt, rel)
end

const function ecs_add_pair(world, subject, first, second)
  ffi.C.ecs_add_id(world, subject, ecs_pair(first, second))
end

const function ecs_has_pair(world, entity, first, second)
  return ffi.C.ecs_has_id(world, entity, ecs_pair(first, second))
end

const function ecs_remove_pair(world, subject, first, second)
  ffi.C.ecs_remove_id(world, subject, ecs_pair(first, second))
end

const ECS_ID_FLAGS_MASK = 0xFFull << 60
const ECS_ENTITY_MASK = 0xFFFFFFFFull
const ECS_GENERATION_MASK = 0xFFFFull << 32

const function ECS_GENERATION(e)
  return (e & ECS_GENERATION_MASK) >> 32
end

const function ECS_GENERATION_INC(e)
  return (e & ~ECS_GENERATION_MASK) | ((0xFFFF & (ECS_GENERATION(e) + 1)) << 32)
end

const ECS_COMPONENT_MASK = ~ECS_ID_FLAGS_MASK

const function ECS_HAS_ID_FLAG(e, flag)
  return (e & flag) ~= 0
end

const function ECS_IS_VALUE_PAIR(id)
  return (id & ECS_ID_FLAGS_MASK) == ffi.C.ECS_VALUE_PAIR
end

const function ECS_IS_PAIR(id)
  return (id & ECS_ID_FLAGS_MASK) == ffi.C.ECS_PAIR or ECS_IS_VALUE_PAIR(id)
end

const function ECS_PAIR_FIRST(e)
  return ecs_entity_t_hi(e & ECS_COMPONENT_MASK)
end

const function ECS_PAIR_SECOND(e)
  return ecs_entity_t_lo(e)
end

const function ecs_pair_first(world, pair)
  return ffi.C.ecs_get_alive(world, ECS_PAIR_FIRST(pair))
end

const function ecs_pair_second(world, pair)
  return ffi.C.ecs_get_alive(world, ECS_PAIR_SECOND(pair))
end

const ecs_pair_relation = ecs_pair_first
const ecs_pair_target = ecs_pair_second

const function ECS_HAS_RELATION(e, rel)
  return ECS_HAS_ID_FLAG(e, ffi.C.ECS_PAIR) and ECS_PAIR_FIRST(e) == rel
end

const function init_scope(world, id)
  const scope = ffi.C.ecs_get_scope(world)
  if scope ~= 0 then
    ecs_add_pair(world, id, ffi.C.EcsChildOf, scope)
  end
end

-- C aliases for the Flecs primitive names accepted by its reflection parser.
ffi.cdef[[
typedef ecs_byte_t byte;
typedef ecs_u8_t u8;
typedef ecs_u16_t u16;
typedef ecs_u32_t u32;
typedef ecs_u64_t u64;
typedef ecs_i8_t i8;
typedef ecs_i16_t i16;
typedef ecs_i32_t i32;
typedef ecs_i64_t i64;
typedef ecs_f32_t f32;
typedef ecs_f64_t f64;
]]

const worlds = setmetatable({}, { __mode = 'k' })
const queries = setmetatable({}, { __mode = 'k' })
const systems = setmetatable({}, { __mode = 'k' })

const function check_world_mutation(world)
  const data = worlds[world]
  if data.running_systems or next(data.iterators) then
    error('Cannot change the world during query or system iteration.', 3)
  end
end

const function query_is_alive(data)
  return data.query ~= nil and (data.entity == 0 or (
    ffi.C.ecs_is_alive(data.world, data.entity)
    and ffi.C.ecs_query_get(data.world, data.entity) == data.query
  ))
end

const function release_query(data)
  if query_is_alive(data) then
    ffi.C.ecs_query_fini(ffi.cast('ecs_query_t*', data.query))
  end
  data.query, data.world = nil, nil
  data.owner.queries[data] = nil
end

const function release_pending_queries(world)
  if world.running_systems or next(world.iterators) then
    return
  end
  for data, pending in pairs(world.queries) do
    if pending then
      release_query(data)
    end
  end
end

const function finish_query(data)
  if data.query == nil then
    return
  end
  const world = data.owner
  if world.running_systems or next(world.iterators) then
    world.queries[data] = true
  else
    release_query(data)
  end
end

const function finish_iterator(world, iterator, completed)
  if world.iterators[iterator] then
    if not completed then
      ffi.C.ecs_iter_fini(iterator)
    end
    world.iterators[iterator] = nil
    release_pending_queries(world)
  end
end

const function component_type(world, ctypes, id)
  if ECS_IS_PAIR(id) then
    id = ffi.C.ecs_get_typeid(world, id)
  end
  -- Entity IDs have 32 index bits and 16 generation bits.
  return ctypes[tonumber(id)]
end

const function visit_batch(it, ctypes, callback, include_entities)
  const args, fields = {}, {}
  const iter = it[0]
  const query = iter.query
  local arg_count = include_entities and 1 or 0
  for index = 0, iter.field_count - 1 do
    const mask = 1ull << index
    if (query.data_fields & mask) == 0 then
      continue
    end

    arg_count = arg_count + 1
    if (iter.set_fields & mask) == 0 then
      continue
    end
    const id = iter.ids[index]
    const ctype = component_type(iter.world, ctypes, id)
    if not ctype then
      continue
    end

    const shared = iter.sources[index] ~= 0
    const sparse = (iter.row_fields & mask) ~= 0
    const size = query.sizes[index] ~= 0 and query.sizes[index] or ctype.size
    local column
    if not sparse then
      column = ffi.cast(ctype.ptr, ffi.C.ecs_base_field_w_size(it, size, index))
      if column == nil then
        continue
      end
    end

    if shared then
      if sparse then
        column = ffi.cast(ctype.ptr, ffi.C.ecs_get_id(iter.world, iter.sources[index], id))
      end
      args[arg_count] = column ~= nil and column[0] or nil
    else
      fields[#fields + 1] = {
        column = column, ctype = ctype, index = index, id = id,
        sparse_base = sparse and size ~= ctype.size, arg = arg_count,
      }
    end
  end

  for row = 0, iter.count - 1 do
    if include_entities then
      args[1] = iter.entities[row]
    end
    for _, field in ipairs(fields) do
      const column = field.column
      if column then
        args[field.arg] = column[row]
      else
        const ctype = field.ctype
        local ptr
        if field.sparse_base then
          ptr = ffi.C.ecs_get_id(iter.world, iter.entities[row], field.id)
        else
          ptr = ffi.C.ecs_field_at_w_size(it, ctype.size, field.index, row)
        end
        args[field.arg] = ptr ~= nil and ffi.cast(ctype.ptr, ptr)[0] or nil
      end
    end
    callback(unpack(args, 1, arg_count))
  end
end

const function iterate_query(it, ctypes, callback, include_entities)
  while ffi.C.ecs_query_next(it) do
    visit_batch(it, ctypes, callback, include_entities)
  end
end

ffi.metatype('ecs_query_t', {
  __index = {
    each = function (self, callback, options)
      const data = queries[self]
      if not data or not query_is_alive(data) then
        error('Query has been destroyed.', 2)
      end

      const world = data.owner
      const system_iterator = world.system_iterator
      if world.running_systems and (not system_iterator or isyieldable()) then
        error('Nested queries must run synchronously inside a system callback.', 2)
      end
      const include_entities = options?.include_entities
      const it = ecs_iter_t_vla(1)
      -- Track a borrowed pointer so an abandoned coroutine can collect its iterator.
      const iterator = ffi.cast('ecs_iter_t*', it)
      const stage = system_iterator and system_iterator.stage or data.world
      it[0] = ffi.C.ecs_query_iter(stage, self)
      world.iterators[iterator] = self
      ffi.gc(it, function ()
        finish_iterator(world, iterator, false)
      end)
      const ok, err = pcall(iterate_query, it, world.component_ctypes, callback, include_entities)
      ffi.gc(it, nil)
      finish_iterator(world, iterator, ok)
      if not ok then
        error(err, 0)
      end
    end,
    fini = function (self)
      const data = queries[self]
      if data then
        queries[self] = nil
        ffi.gc(self, nil)
        finish_query(data)
      end
    end,
  },
})

-- Only Lua calls through run_systems can dispatch Lua systems. Each native
-- invocation tracks which systems have failed and their error messages.
local active_system_run

local function dispatch_system(it)
  const run = active_system_run
  if not run or it.world ~= run.world then
    return
  end
  const world = run.data
  const system = run.systems[tonumber(it.system)]
  if not system or run.failed[system] then
    return
  end
  const previous_iterator = world.system_iterator
  world.system_iterator = it
  const ok, result = pcall(visit_batch, it, world.component_ctypes,
    system.callback, system.include_entities)
  world.system_iterator = previous_iterator
  if not ok then
    run.failed[system] = true -- Skip the system's remaining batches this call.
    local errors = run.errors
    errors[#errors + 1] = result or false
  end
end

const system_callback = ffi.cast('ecs_iter_action_t', dispatch_system)

local function prune_systems(world)
  const callbacks = systems[world]
  for key, system in pairs(callbacks) do
    const native = ffi.C.ecs_is_alive(world, system.entity) and ffi.C.ecs_system_get(world, system.entity)
    if not native or native == nil or native.action ~= system_callback then
      callbacks[key] = nil
    end
  end
end

local function call_systems_native(fn, ...)
  return fn(...)
end
-- An FFI call can get hot before any Lua system matches.
require('jit').off(call_systems_native)

local function run_systems(world, fn, ...)
  check_world_mutation(world)
  const data = worlds[world]
  const run = { world = world, data = data, systems = systems[world], failed = {}, errors = {} }
  const previous = active_system_run
  active_system_run = run
  data.running_systems = true
  const ok, result = pcall(call_systems_native, fn, run.world, ...)
  data.running_systems = false
  active_system_run = previous
  release_pending_queries(data)
  prune_systems(world)
  if not ok then
    error(result, 0)
  end
  const errors = run.errors
  if #errors > 0 then
    for i = 1, #errors do
      const message = errors[i]
      errors[i] = type(message) == 'string' and message:gsub('[\r\n]+', ' ') or 'Non-string system callback error.'
    end
    error(table.concat(errors, '\n'), 0)
  end
  return result
end

const system_builder = {}
system_builder.__index = system_builder

function system_builder:each(callback, options)
  if callback == nil then
    error('Expected a system callback.', 2)
  end
  const world = self.world
  const include_entities = options?.include_entities
  check_world_mutation(world)

  const desc = ecs_system_desc_t_vla(1)
  desc[0].query.expr = self.expr
  desc[0].query.cache_kind = self.cache_kind
  desc[0].phase = ffi.C.EcsOnUpdate
  desc[0].callback = system_callback

  const entity = ffi.C.ecs_system_init(world, desc)
  if entity == 0 then
    error('Failed to create system.', 2)
  end
  systems[world][tonumber(entity)] = {
    entity = entity,
    callback = callback,
    include_entities = include_entities,
  }
  return entity
end

const world_info_fields = {
  'last_component_id', 'delta_time_raw', 'delta_time', 'time_scale', 'target_fps',
  'frame_time_total', 'system_time_total', 'emit_time_total', 'merge_time_total', 'rematch_time_total',
  'world_time_total', 'world_time_total_raw', 'frame_count_total', 'merge_count_total',
  'eval_comp_monitors_total', 'rematch_count_total', 'id_create_total', 'id_delete_total',
  'table_create_total', 'table_delete_total', 'pipeline_build_count_total', 'systems_ran_total',
  'observers_ran_total', 'queries_ran_total', 'tag_id_count', 'component_id_count',
  'pair_id_count', 'table_count', 'creation_time',
}
const command_fields = {
  'add_count', 'remove_count', 'delete_count', 'clear_count', 'set_count', 'ensure_count',
  'modified_count', 'discard_count', 'event_count', 'other_count', 'batched_entity_count', 'batched_command_count',
}

const function field_label(name)
  return (name:gsub('_', ' '):gsub('^%l', string.upper))
end

ffi.metatype('ecs_world_info_t', {
  __tostring = function (self)
    const buf = buffer.new()
    for _, field in ipairs(world_info_fields) do
      buf:put(field_label(field), ': ', self[field], '\n')
    end
    for _, field in ipairs(command_fields) do
      buf:put('Command ', field:gsub('_', ' '), ': ', self.cmd[field], '\n')
    end
    buf:put('Name prefix: ', self.name_prefix ~= nil and ffi.string(self.name_prefix) or '(null)')
    return buf:get()
  end,
})

const stats_groups = {
  {
    'entities',
    'count',
    'not_alive_count',
  },
  {
    'components',
    'tag_count',
    'component_count',
    'pair_count',
    'type_count',
    'create_count',
    'delete_count',
  },
  {
    'tables',
    'count',
    'empty_count',
    'create_count',
    'delete_count',
  },
  {
    'queries',
    'query_count',
    'observer_count',
    'system_count',
  },
  {
    'commands',
    'add_count',
    'remove_count',
    'delete_count',
    'clear_count',
    'set_count',
    'ensure_count',
    'modified_count',
    'other_count',
    'discard_count',
    'batched_entity_count',
    'batched_count',
  },
  {
    'frame',
    'frame_count',
    'merge_count',
    'rematch_count',
    'pipeline_build_count',
    'systems_ran',
    'observers_ran',
    'event_emit_count',
  },
  {
    'performance',
    'world_time_raw',
    'world_time',
    'frame_time',
    'system_time',
    'emit_time',
    'merge_time',
    'rematch_time',
    'fps',
    'delta_time',
  },
  {
    'memory',
    'alloc_count',
    'realloc_count',
    'free_count',
    'outstanding_alloc_count',
    'block_alloc_count',
    'block_free_count',
    'block_outstanding_alloc_count',
    'stack_alloc_count',
    'stack_free_count',
    'stack_outstanding_alloc_count',
  },
  {
    'http',
    'request_received_count',
    'request_invalid_count',
    'request_handled_ok_count',
    'request_handled_error_count',
    'request_not_handled_count',
    'request_preflight_count',
    'send_ok_count',
    'send_error_count',
    'busy_count',
  },
}

const ecs_world_stats_t = ffi.metatype('ecs_world_stats_t', {
  __tostring = function (self)
    const buf = buffer.new()
    for _, group in ipairs(stats_groups) do
      const key = group[1]
      const label = key == 'http' and 'HTTP' or field_label(key)
      for i = 2, #group do
        const field = group[i]
        buf:put(label, ' ', field:gsub('_', ' '), ':', self[key][field].counter.value[self.t], '\n')
      end
    end
    return buf:get()
  end,
})

const cache_options = {
  default = ffi.C.EcsQueryCacheDefault,
  auto = ffi.C.EcsQueryCacheAuto,
  all = ffi.C.EcsQueryCacheAll,
  none = ffi.C.EcsQueryCacheNone,
}

const function check_options(options, fields)
  if options == nil then
    return
  end

  for option in pairs(options) do
    for i = 1, #fields do
      if fields[i] == option then
        goto next
      end
    end

    error('Unknown option "' .. option .. '"', 3)
    ::next::
  end
end

const world_query_options = {'cached'}
const world_script_run_options = {'skip_unknown', 'ir'}

local function check_pipeline(world, pipeline)
  if not is_entity(pipeline) or not ffi.C.ecs_is_alive(world, pipeline)
    or not ffi.C.ecs_has_id(world, pipeline, ffi.C.FLECS_IDEcsPipelineID_)
  then
    error('Expected a live pipeline entity.', 3)
  end
end

const function new_enum_type(world, name, description, kind)
  check_world_mutation(world)
  if ffi.C.ecs_lookup(world, name) ~= 0 then
    error('Component already exists.', 3)
  end
  const component = ffi.C.ecs_entity_init(world, ecs_entity_desc_t({ use_low_id = true }))
  if component == 0 then
    return
  end
  ffi.C.ecs_set_name(world, component, name)
  if ffi.C.ecs_meta_from_desc(world, component, kind, description) ~= 0 then
    ffi.C.ecs_delete(world, component)
    error('Invalid descriptor.', 3)
  end
  init_scope(world, component)
  return component
end

local next_struct_type = 0

ffi.metatype('ecs_world_t', {
  __index = {
    info = function (self)
      return ffi.C.ecs_get_world_info(self)
    end,
    stats = function (self, stats)
      stats = stats or ecs_world_stats_t()
      ffi.C.ecs_world_stats_get(self, stats)
      return stats
    end,
    dim = function (self, entity_count)
      check_world_mutation(self)
      ffi.C.ecs_dim(self, entity_count)
    end,
    quit = ffi.C.ecs_quit,
    should_quit = ffi.C.ecs_should_quit,
    progress = function (self, delta_time)
      return run_systems(self, ffi.C.ecs_progress, delta_time or 0)
    end,
    run = function (self, system, delta_time)
      if not is_entity(system) or not ffi.C.ecs_is_alive(self, system) or ffi.C.ecs_system_get(self, system) == nil then
        error('Expected a live system entity.', 2)
      end
      return run_systems(self, ffi.C.ecs_run, system, delta_time or 0, nil)
    end,
    get_pipeline = ffi.C.ecs_get_pipeline,
    set_pipeline = function (self, pipeline)
      check_world_mutation(self)
      check_pipeline(self, pipeline)
      ffi.C.ecs_set_pipeline(self, pipeline)
    end,
    run_pipeline = function (self, pipeline, delta_time)
      if pipeline == nil or pipeline == 0 then
        pipeline = ffi.C.ecs_get_pipeline(self)
      end
      check_pipeline(self, pipeline)
      return run_systems(self, ffi.C.ecs_run_pipeline, pipeline, delta_time or 0)
    end,
    set_time_scale = function (self, scale)
      check_world_mutation(self)
      ffi.C.ecs_set_time_scale(self, scale)
    end,
    reset_clock = function (self)
      check_world_mutation(self)
      ffi.C.ecs_reset_clock(self)
    end,
    get_interval = ffi.C.ecs_get_interval,
    set_interval = function (self, timer, interval)
      check_world_mutation(self)
      return ffi.C.ecs_set_interval(self, timer or 0, interval)
    end,
    set_rate = function (self, filter, rate, source)
      check_world_mutation(self)
      return ffi.C.ecs_set_rate(self, filter or 0, rate, source or 0)
    end,
    set_tick_source = function (self, system, source)
      check_world_mutation(self)
      ffi.C.ecs_set_tick_source(self, system, source)
    end,
    get_entities = function (self)
      local entities = ffi.C.ecs_get_entities(self)
      local alive = {}
      local dead = {}

      for i = 0, entities.alive_count - 1 do
        table.insert(alive, entities.ids[i])
      end

      for i = entities.alive_count, entities.count - 1 do
        table.insert(dead, entities.ids[i])
      end

      return { alive = alive, dead = dead }
    end,
    get_flags = ffi.C.ecs_world_get_flags,
    measure_frame_time = ffi.C.ecs_measure_frame_time,
    measure_system_time = ffi.C.ecs_measure_system_time,
    set_target_fps = ffi.C.ecs_set_target_fps,
    set_default_query_flags = function (self, flags)
      ffi.C.ecs_set_default_query_flags(self, flags)
    end,
    new = function (self, arg1, arg2)
      check_world_mutation(self)
      local entity, name
      if arg2 then
        if not is_entity(arg1) or type(arg2) ~= 'string' then
          error('Expected an entity ID followed by a name.', 2)
        end
        entity, name = arg1, arg2
      else
        if arg1 and type(arg1) ~= 'string' then
          error('Expected a name.', 2)
        end
        name = arg1
      end

      if not entity or entity == 0 then
        if name then
          const existing = ffi.C.ecs_lookup(self, name)
          if existing ~= 0 then
            return existing
          end
        end
        entity = ffi.C.ecs_new(self)
      elseif ffi.C.ecs_is_alive(self, entity) then
        const existing = ffi.C.ecs_get_name(self, entity)
        if existing ~= nil then
          if ffi.string(existing) ~= name then
            error('Entity redefined with a different name.', 2)
          end
          return entity
        end
      else
        ffi.C.ecs_make_alive(self, entity)
      end

      init_scope(self, entity)
      if name then
        ffi.C.ecs_set_name(self, entity, name)
      end
      return entity ~= 0 and entity or nil
    end,
    delete = function (self, entity)
      if is_entity(entity) then
        check_world_mutation(self)
        ffi.C.ecs_delete(self, entity)
      else
        for i = 1, #entity do
          const id = entity[i]
          -- Indexing the caller's list can run Lua code that starts an iterator.
          check_world_mutation(self)
          ffi.C.ecs_delete(self, id)
        end
      end
      prune_systems(self)
    end,
    new_tag = function (self, name)
      local entity = ffi.C.ecs_lookup(self, name)
      if entity == 0 then
        check_world_mutation(self)
        entity = ffi.C.ecs_set_name(self, entity, name)
      end

      return entity ~= 0 and entity or nil
    end,
    name = function (self, entity, numeric_name)
      local name = ffi.C.ecs_get_name(self, entity)
      if name ~= nil then
        return ffi.string(name)
      elseif numeric_name and self:is_alive(entity) then
        return '#' .. tostring(entity)
      end
    end,
    set_name = function (self, entity, name)
      check_world_mutation(self)
      ffi.C.ecs_set_name(self, entity, name)
    end,
    symbol = function (self, entity)
      local symbol = ffi.C.ecs_get_symbol(self, entity)
      if symbol ~= nil then
        return ffi.string(symbol)
      end
    end,
    path = function (self, entity)
      local path = ffi.C.ecs_get_path_w_sep(self, 0, entity, '.', nil)
      local ret = ffi.string(path)
      ffi.C.ecs_os_api.free_(path)
      return ret
    end,
    lookup = function (self, path)
      local ret = ffi.C.ecs_lookup(self, path)
      return ret ~= 0 and ret or nil
    end,
    lookup_child = function (self, parent, name)
      local ret = ffi.C.ecs_lookup_child(self, parent, name)
      return ret ~= 0 and ret or nil
    end,
    lookup_path = function (self, parent, path, sep, prefix)
      local ret = ffi.C.ecs_lookup_path_w_sep(self, parent, path, sep, prefix, false)
      return ret ~= 0 and ret or nil
    end,
    lookup_symbol = function (self, symbol)
      local ret = ffi.C.ecs_lookup_symbol(self, symbol, true, false)
      return ret ~= 0 and ret or nil
    end,
    set_alias = function (self, entity, name)
      check_world_mutation(self)
      ffi.C.ecs_set_alias(self, entity, name)
    end,
    has = function (self, entity, arg1, arg2)
      if entity and arg1 and arg2 then
        return ecs_has_pair(self, entity, arg1, arg2)
      else
        return ffi.C.ecs_has_id(self, entity, arg1)
      end
    end,
    owns = ffi.C.ecs_owns_id,
    is_alive = ffi.C.ecs_is_alive,
    is_valid = ffi.C.ecs_is_valid,
    alive = ffi.C.ecs_get_alive,
    make_alive = function (self, entity)
      check_world_mutation(self)
      ffi.C.ecs_make_alive(self, entity)
    end,
    exists = ffi.C.ecs_exists,
    add = function (self, entity, arg1, arg2)
      check_world_mutation(self)
      if entity and arg1 and arg2 then
        ecs_add_pair(self, entity, arg1, arg2)
      else
        ffi.C.ecs_add_id(self, entity, arg1)
      end
    end,
    remove = function (self, entity, arg1, arg2)
      check_world_mutation(self)
      if arg1 and arg2 then
        ecs_remove_pair(self, entity, arg1, arg2)
      else
        ffi.C.ecs_remove_id(self, entity, arg1)
      end
      prune_systems(self)
    end,
    clear = function (self, entity)
      check_world_mutation(self)
      ffi.C.ecs_clear(self, entity)
      prune_systems(self)
    end,
    enable = function (self, entity, component)
      check_world_mutation(self)
      if component then
        ffi.C.ecs_enable_id(self, entity, component, true)
      else
        ffi.C.ecs_enable(self, entity, true)
      end
    end,
    disable = function (self, entity, component)
      check_world_mutation(self)
      if component then
        ffi.C.ecs_enable_id(self, entity, component, false)
      else
        ffi.C.ecs_enable(self, entity, false)
      end
    end,
    count = ffi.C.ecs_count_id,
    delete_children = function (self, parent)
      check_world_mutation(self)
      ffi.C.ecs_delete_with(self, ecs_pair(ffi.C.EcsChildOf, parent))
      prune_systems(self)
    end,
    parent = function (self, entity)
      local ret = ffi.C.ecs_get_target(self, entity, ffi.C.EcsChildOf, 0)
      return ret
    end,
    is_component_enabled = ffi.C.ecs_is_enabled_id,
    pair = ecs_pair,
    is_pair = ECS_IS_PAIR,
    pair_target = function (self, pair)
      return ffi.C.ecs_get_alive(self, ffi.cast(uint32_t, pair))
    end,
    add_is_a = function (self, entity, base)
      check_world_mutation(self)
      ecs_add_pair(self, entity, ffi.C.EcsIsA, base)
    end,
    remove_is_a = function (self, entity, base)
      check_world_mutation(self)
      ecs_remove_pair(self, entity, ffi.C.EcsIsA, base)
    end,
    add_child_of = function (self, entity, parent)
      check_world_mutation(self)
      ecs_add_pair(self, entity, ffi.C.EcsChildOf, parent)
    end,
    remove_child_of = function (self, entity, parent)
      check_world_mutation(self)
      ecs_remove_pair(self, entity, ffi.C.EcsChildOf, parent)
    end,
    auto_override = function (self, entity, component)
      check_world_mutation(self)
      ffi.C.ecs_add_id(self, entity, ffi.C.ECS_AUTO_OVERRIDE | component)
    end,
    new_enum = function (self, name, description)
      return new_enum_type(self, name, description, ffi.C.EcsEnumType)
    end,
    new_bitmask = function (self, name, description)
      return new_enum_type(self, name, description, ffi.C.EcsBitmaskType)
    end,
    new_array = function (self, name, element, count)
      if count < 0 or count > 0x7fffffff then
        error(string.format('Element count out of range (%f)', count), 2)
      end

      check_world_mutation(self)
      if ffi.C.ecs_lookup(self, name) ~= 0 then
        error('Component already exists.', 2)
      end

      local component = ffi.C.ecs_array_init(self, ecs_array_desc_t({ type = element, count = count }))
      if component == 0 then
        return
      end
      ffi.C.ecs_set_name(self, component, name)

      init_scope(self, component)
      return component
    end,
    new_struct = function (self, name, description, options)
      check_world_mutation(self)
      if ffi.C.ecs_lookup(self, name) ~= 0 then
        error('Component already exists.', 2)
      end

      local c_name = options?.c_name or name
      if not c_name:match '^[_%a][_%w]*$' then
        error('Expected a C identifier for the struct type.', 2)
      end
      if pcall(ffi.typeof, c_name) then
        if options?.c_name then
          error('C type already exists: ' .. c_name, 2)
        end
        repeat
          next_struct_type = next_struct_type + 1
          c_name = 'flecs_luajit_struct_' .. next_struct_type
        until not pcall(ffi.typeof, c_name)
      end
      ffi.cdef('typedef struct ' .. c_name .. ' ' .. description .. ' ' .. c_name .. ';')
      const struct = ffi.typeof(c_name)
      const ctype = {
        struct = struct,
        ptr = ffi.typeof('$*', struct),
        size = ffi.sizeof(struct),
      }

      const component = ffi.C.ecs_entity_init(self, ecs_entity_desc_t({ use_low_id = true }))
      if component == 0 then
        return
      end
      ffi.C.ecs_set_name(self, component, name)
      if c_name ~= name then
        ffi.C.ecs_set_symbol(self, component, c_name)
      end

      const reflection = options?.reflection
      if reflection == false then
        local desc = ecs_component_desc_t({
          entity = component, type = { size = ctype.size, alignment = ffi.alignof(struct) },
        })
        if ffi.C.ecs_component_init(self, desc) == 0 then
          ffi.C.ecs_delete(self, component)
          error('Failed to register component.', 2)
        end
      else
        if ffi.C.ecs_meta_from_desc(self, component, ffi.C.EcsStructType, reflection or description) ~= 0 then
          ffi.C.ecs_delete(self, component)
          error('Invalid Flecs struct descriptor.', 2)
        end
        const native = ffi.C.ecs_get_type_info(self, component)
        if native == nil or native.size ~= ctype.size or native.alignment ~= ffi.alignof(struct) then
          ffi.C.ecs_delete(self, component)
          error('Flecs component layout differs from its C type.', 2)
        end

        -- LuaJIT keeps metatypes for the lifetime of the Lua state.
        const owner = setmetatable({ self }, { __mode = 'v' })
        ffi.metatype(struct, {
          __tostring = function (value)
            const world = owner[1]
            if world and world:is_alive(component) then
              const ptr = ffi.C.ecs_ptr_to_expr(world, component, value)
              if ptr ~= nil then
                const result = ffi.string(ptr)
                ffi.C.ecs_os_api.free_(ptr)
                return result
              end
            end
            return c_name
          end,
        })
      end

      worlds[self].component_ctypes[tonumber(component)] = ctype
      init_scope(self, component)
      return component, struct
    end,
    new_alias = function (self, name, alias)
      check_world_mutation(self)
      local type_entity = ffi.C.ecs_lookup(self, name)
      if type_entity == 0 then
        error('Component does not exist.', 2)
      end

      if not ffi.C.ecs_has_id(self, type_entity, ffi.C.FLECS_IDEcsComponentID_) then
        error('Not a component,', 2)
      end

      if ffi.C.ecs_get_id(self, type_entity, ffi.C.FLECS_IDEcsTypeID_) == nil then
        error('Missing descriptor.', 2)
      end

      if ffi.C.ecs_lookup(self, alias) ~= 0 then
        error('Alias already exists.', 2)
      end

      local component = ffi.C.ecs_entity_init(self, ecs_entity_desc_t({ use_low_id = true }))
      if component == 0 then
        return
      end
      ffi.C.ecs_set_name(self, component, alias)
      -- TODO: Should we copy components?

      init_scope(self, component)
      return component
    end,
    new_prefab = function (self, id, expression)
      check_world_mutation(self)
      local entity
      if not id then
        entity = ffi.C.ecs_new(self)
        init_scope(self, entity)
        ffi.C.ecs_add_id(self, entity, ffi.C.EcsPrefab)
      else
        entity = ffi.C.ecs_entity_init(self, ecs_entity_desc_t({
          name = id,
          add_expr = expression,
          add = uint64_t_vla(2, { ffi.C.EcsPrefab, 0 }),
        }))
      end

      return entity ~= 0 and entity or nil
    end,
    get = function (self, entity, component)
      if not ffi.C.ecs_is_alive(self, entity) then
        return nil
      end
      const ctype = component_type(self, worlds[self].component_ctypes, component)
      if not ctype and ffi.C.ecs_get_typeid(self, component) == 0 then
        return nil
      end
      const ptr = ffi.C.ecs_get_id(self, entity, component)
      if ptr == nil then
        return nil
      end
      return ctype and ffi.cast(ctype.ptr, ptr)[0] or ptr
    end,
    set = function (self, entity, component, value)
      check_world_mutation(self)
      const ctype = component_type(self, worlds[self].component_ctypes, component)
      if type(value) == 'table' then
        value = ctype.struct(value)
      end
      const size = ctype and ctype.size or ffi.C.ecs_get_type_info(self, component).size
      ffi.C.ecs_set_id(self, entity, component, size, value)
    end,
    singleton_add = function (self, component)
      self:add(component, component)
    end,
    singleton_remove = function (self, component)
      self:remove(component, component)
    end,
    singleton_get = function (self, component)
      return self:get(component, component)
    end,
    singleton_set = function (self, component, value)
      self:set(component, component, value)
    end,
    query = function (self, query, options)
      check_options(options, world_query_options)
      const query_description = ecs_query_desc_t_vla(1)
      query_description[0].expr = query
      query_description[0].cache_kind = cache_options[options?.cached] or ffi.C.EcsQueryCacheDefault

      check_world_mutation(self)
      const query = ffi.C.ecs_query_init(self, query_description)
      if query == nil then
        error('Failed to create query.', 2)
      end

      const world = worlds[self]
      const data = {
        world = self,
        owner = world,
        query = ffi.cast('const ecs_query_t*', query),
        entity = query.entity,
      }
      -- False is live, true is awaiting cleanup after iteration.
      world.queries[data] = false
      queries[query] = data
      return ffi.gc(query, function () finish_query(data) end), data.entity ~= 0 and data.entity or nil
    end,
    system = function (self, expr, options)
      check_options(options, world_query_options)
      return setmetatable({
        world = self,
        expr = expr,
        cache_kind = cache_options[options?.cached] or ffi.C.EcsQueryCacheDefault,
      }, system_builder)
    end,
    script_run = function (self, name, code, options)
      check_options(options, world_script_run_options)
      local description
      if options then
        description = ecs_script_eval_desc_t_vla(1)
        description[0].skip_unknown = options.skip_unknown or 0
        description[0].ir = options.ir or 0
      end
      const result = ecs_script_eval_result_t_vla(1)

      check_world_mutation(self)
      const status = ffi.C.ecs_script_run_w_desc(self, name, code, description, result)
      prune_systems(self)
      if status ~= 0 then
        const error_string = ffi.string(result[0].error)
        ffi.C.ecs_os_api.free_(result[0].error)
        error(tostring(name or '<Name me!>') .. ':' ..  error_string, 2)
      end
    end
  },
  __tostring = function (self)
    return string.format('Flecs world 0x%x', ffi.cast(uint64_t, self))
  end,
})

const function finish_world(world, data)
  for iterator in pairs(data.iterators) do
    finish_iterator(data, iterator, false)
  end
  for query in pairs(data.queries) do
    release_query(query)
  end
  ffi.C.ecs_fini(world)
end

local ret = {}

function ret.init()
  const world = ffi.C.ecs_init()
  const data = {
    component_ctypes = {},
    iterators = {},
    queries = {},
  }
  ffi.C.ecs_set_alias(world, ffi.C.FLECS_IDecs_i32_tID_, 'int')
  worlds[world] = data
  systems[world] = {}
  return ffi.gc(world, function (world) finish_world(world, data) end)
end

return ret
