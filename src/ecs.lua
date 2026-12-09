# 2
const ffi = require 'ffi'
const buffer = require 'string.buffer'
const table = table
const isyieldable = coroutine.isyieldable

const ecs_world_stats_t = ffi.typeof 'ecs_world_stats_t'
const ecs_metric_t = ffi.typeof 'ecs_metric_t'
const uint32_t = ffi.typeof 'uint32_t'
const uint64_t = ffi.typeof 'uint64_t'
const uint64_t_vla = ffi.typeof 'uint64_t[?]'
const ecs_entity_desc_t = ffi.typeof 'ecs_entity_desc_t'
const ecs_array_desc_t = ffi.typeof 'ecs_array_desc_t'
const ecs_struct_desc_t = ffi.typeof 'ecs_struct_desc_t'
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

const function ecs_get_path(world, entity)
  return ffi.C.ecs_get_path_w_sep(world, 0, entity, '.', nil)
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

-- Only these scalar types may cross the sandbox boundary. In particular, do
-- not resolve user-provided type names through the world's editable aliases.
const scalar_types = {
  bool         = { c = 'bool',          id = ffi.C.FLECS_IDecs_bool_tID_   },
  char         = { c = 'char',          id = ffi.C.FLECS_IDecs_char_tID_   },
  byte         = { c = 'unsigned char', id = ffi.C.FLECS_IDecs_byte_tID_   },
  u8           = { c = 'uint8_t',       id = ffi.C.FLECS_IDecs_u8_tID_     },
  u16          = { c = 'uint16_t',      id = ffi.C.FLECS_IDecs_u16_tID_    },
  u32          = { c = 'uint32_t',      id = ffi.C.FLECS_IDecs_u32_tID_    },
  u64          = { c = 'uint64_t',      id = ffi.C.FLECS_IDecs_u64_tID_    },
  i8           = { c = 'int8_t',        id = ffi.C.FLECS_IDecs_i8_tID_     },
  i16          = { c = 'int16_t',       id = ffi.C.FLECS_IDecs_i16_tID_    },
  i32          = { c = 'int32_t',       id = ffi.C.FLECS_IDecs_i32_tID_    },
  i64          = { c = 'int64_t',       id = ffi.C.FLECS_IDecs_i64_tID_    },
  f32          = { c = 'float',         id = ffi.C.FLECS_IDecs_f32_tID_    },
  f64          = { c = 'double',        id = ffi.C.FLECS_IDecs_f64_tID_    },
  ecs_entity_t = { c = 'ecs_entity_t',  id = ffi.C.FLECS_IDecs_entity_tID_ },
  ecs_id_t     = { c = 'ecs_id_t',      id = ffi.C.FLECS_IDecs_id_tID_     },
}
const scalar_aliases = {
  uint8_t = 'u8',
  uint16_t = 'u16',
  uint32_t = 'u32',
  uint64_t = 'u64',
  int8_t = 'i8',
  int16_t = 'i16',
  int32_t = 'i32',
  int64_t = 'i64',
  float = 'f32',
  double = 'f64',
  int = 'i32',
}

const function check_c_identifier(identifier)
  if type(identifier) ~= 'string' then
    error('Expected a C identifier string.', 3)
  end
  if not identifier:match '^%a[%a_%d]*$' then
    error('Not a valid C identifier: "' .. identifier .. '"', 3)
  end
end

const MAX_STRUCT_MEMBERS = ffi.sizeof(ecs_struct_desc_t().members) / ffi.sizeof('ecs_member_t')

const function parse_struct(description)
  if type(description) ~= 'string' then
    error('Expected a struct descriptor string.', 3)
  end

  const body = description:match('^%s*{(.*)}%s*$')
  if not body then
    error('Expected a struct descriptor of the form { type field; ... }.', 3)
  end

  local fields, declarations, names = {}, {}, {}
  local pos = 1
  while not body:sub(pos):match('^%s*$') do
    local first, last, type_name, name = body:find('%s*([A-Za-z_][A-Za-z_0-9]*)%s+([A-Za-z_][A-Za-z_0-9]*)%s*;', pos)
    if first ~= pos then
      error('Invalid struct field: only scalar declarations are allowed.', 3)
    end
    local scalar = scalar_types[scalar_aliases[type_name] or type_name]
    if not scalar then
      error('Unsupported struct field type: ' .. type_name, 3)
    end
    if names[name] then
      error('Duplicate struct field: ' .. name, 3)
    end
    if #fields == MAX_STRUCT_MEMBERS then
      error('Too many struct fields.', 3)
    end
    names[name] = true
    fields[#fields + 1] = { name = name, scalar = scalar }
    declarations[#declarations + 1] = scalar.c .. ' ' .. name .. ';'
    pos = last + 1
  end
  if #fields == 0 then
    error('A struct must have at least one field.', 3)
  end

  -- Compile just an anonymous type from validated tokens. No declarations or
  -- user-selected typedef names are added to LuaJIT's global C namespace.
  local struct = ffi.typeof('struct { ' .. table.concat(declarations, ' ') .. ' }')
  return fields, struct
end

const worlds = setmetatable({}, { __mode = 'k' })
-- The address identifies the handle without keeping it alive.
const queries = {}

const function check_world_mutation(world)
  const data = worlds[world]
  if data.running_systems then
    error('Cannot change the world while systems are running.', 3)
  end
  if next(data.iterators) then
    error('Cannot change the world while a query is iterating.', 3)
  end
end

local function query_is_alive(data)
  -- Flecs can destroy a cached query when its backing entity is deleted.
  return data.entity == 0 or (
    ffi.C.ecs_is_alive(data.world, data.entity)
    and ffi.C.ecs_query_get(data.world, data.entity) == data.query
  )
end

local function release_query(data)
  if query_is_alive(data) then
    ffi.C.ecs_query_fini(data.query)
  end
end

local function release_pending_queries(world)
  const pending = world.pending_queries
  if pending and not world.running_systems and not next(world.iterators) then
    world.pending_queries = nil
    for i = 1, #pending do
      release_query(pending[i])
    end
  end
end

local function finish_query(handle)
  local key = string.format('%p', handle)
  local data = queries[key]
  if data then
    queries[key] = nil
    const world = worlds[data.world]
    if world.running_systems or next(world.iterators) then
      -- Freeing a cached query can delete its backing entity.
      world.pending_queries = world.pending_queries or {}
      table.insert(world.pending_queries, data)
    else
      release_query(data)
    end
  end
end

const function finish_iterator(world, it, completed)
  if not world.iterators[it] then
    return
  end
  if not completed then
    ffi.C.ecs_iter_fini(it)
  end
  world.iterators[it] = nil
  release_pending_queries(world)
end

-- Returns a borrowed pointer to the field's storage for this row, valid only
-- for the current batch. Shared rows use the same pointer. Sparse rows can return NULL.
const function row_pointer(it, field, row)
  if field.stride == false then
    return ffi.C.ecs_field_at_w_size(it, field.size, field.index, row)
  end
  const column = field.column
  return field.stride == 0 and column or column + row
end

const function iterate_rows(it, out_fields, component_ctypes, callback, options, buffers, batch_ready)
  buffers = buffers or { fields = {}, args = {}, reads = {}, writes = {} }
  const include_entities = options?.include_entities
  const iter = it[0]
  const query = iter.query[0]
  const fields, args, reads, writes = buffers.fields, buffers.args, buffers.reads, buffers.writes
  while batch_ready or ffi.C.ecs_query_next(it) do
    -- Set up the field accesses for this batch.
    local arg_count, read_count, write_count = 0, 0, 0
    for index = 0, iter.field_count - 1 do
      -- Flecs stores one bit per field. Only data fields get a callback slot.
      const mask = 1ull << index
      if (query.data_fields & mask) == 0 then
        continue
      end

      arg_count = arg_count + 1
      args[arg_count] = nil
      -- Unset fields and components without a registered Lua type leave a nil slot.
      const ctype = (iter.set_fields & mask) ~= 0 and component_ctypes[tostring(iter.ids[index])]
      if not ctype then
        continue
      end

      -- The query size belongs to the declared type. A nonzero source means
      -- the field comes from another entity and all rows share its value.
      const query_size = query.sizes[index]
      const shared = iter.sources[index] ~= 0
      local column, stride
      -- Sparse fields require a native lookup for each row.
      if (iter.row_fields & mask) ~= 0 then
        -- Flecs' sparse accessor requires the matched and declared sizes to agree.
        if query_size ~= 0 and query_size ~= ctype.size then
          continue
        end
        stride = false
      else
        -- Pointer arithmetic on an owned column must step by its actual row size.
        if not shared and iter.columns ~= nil and ffi.C.ecs_field_stride(it, index) ~= ctype.size then
          continue
        end
        -- The base-field accessor accepts the declared size and uses the actual
        -- column stride to locate derived components. Copy the matched type's size.
        const size = query_size ~= 0 and query_size or ctype.size
        column = ffi.cast(ctype.ptr, ffi.C.ecs_base_field_w_size(it, size, index))
        if column == nil then
          continue
        end
        stride = shared and 0 or 1
      end

      local field = fields[index]
      if not field then
        field = { index = index }
        fields[index] = field
      end
      -- Cache one buffer per matched type. The remaining entries describe this
      -- batch's storage, copy size and callback slot for both row loops.
      const value = field[ctype] or ctype.struct()
      field[ctype] = value
      field.value = value
      field.size = ctype.size
      field.column = column
      field.stride = stride
      field.arg = arg_count
      args[arg_count] = value
      -- Explicit [out] fields supply a buffer without reading the stored value.
      if (out_fields & mask) == 0 then
        read_count = read_count + 1
        reads[read_count] = field
      end
      -- Flecs marks writable fields and treats shared matches as read-only by default.
      if (query.write_fields & mask) ~= 0 and not (shared and (query.shared_readonly_fields & mask) ~= 0) then
        write_count = write_count + 1
        writes[write_count] = field
      end
    end

    for row = 0, iter.count - 1 do
      for j = 1, read_count do
        const field = reads[j]
        const ptr = row_pointer(it, field, row)
        if field.stride == false then
          args[field.arg] = ptr ~= nil and field.value or nil
        end
        if ptr ~= nil then
          ffi.copy(field.value, ptr, field.size)
        end
      end

      if include_entities then
        callback(iter.entities[row], unpack(args, 1, arg_count))
      else
        callback(unpack(args, 1, arg_count))
      end

      -- If benchmarks justify it, reuse the pointer from copy-in for sparse fields
      -- that are both readable and writable to save a second Flecs lookup.
      for j = 1, write_count do
        const field = writes[j]
        const ptr = row_pointer(it, field, row)
        if ptr ~= nil then
          ffi.copy(ptr, field.value, field.size)
        end
      end
    end
    if batch_ready then
      return buffers
    end
  end
end

local function query_out_fields(query)
  local mask = 0ull
  for i = 0, query.term_count - 1 do
    const term = query.terms[i]
    if term.inout == ffi.C.EcsOut and term.field_index >= 0 then
      mask = mask | (1ull << term.field_index)
    end
  end
  return mask & ~query.read_fields
end

const iterator_guard_t = ffi.typeof 'struct {}'

const query_handle = ffi.metatype('struct {}', {
  __index = {
    each = function (self, callback, options)
      local data = type(self) == 'cdata' and queries[string.format('%p', self)]
      if not data or not query_is_alive(data) then
        error('Invalid query object.', 2)
      end

      const world = worlds[data.world]
      const system_iterator = world.system_iterator
      if world.running_systems and (not system_iterator or isyieldable()) then
        error('Nested queries must run synchronously inside a system callback.', 2)
      end
      const it = ecs_iter_t_vla(1)
      -- The guard can be collected when a suspended coroutine is abandoned.
      const guard = ffi.gc(iterator_guard_t(), function ()
        finish_iterator(world, it, false)
      end)
      const query_world = system_iterator and system_iterator.stage or data.world
      it[0] = ffi.C.ecs_query_iter(query_world, data.query)
      world.iterators[it] = self
      const ok, err = pcall(iterate_rows, it, data.out_fields, world.component_ctypes, callback, options)
      -- An iterator that ran to completion is finished automatically.
      ffi.gc(guard, nil)
      finish_iterator(world, it, ok)
      if not ok then
        error(err, 0)
      end
    end
  },
  __metatable = false,
})

-- Only Lua calls through run_systems can dispatch Lua systems. Each native
-- invocation owns its buffers, failures and pending error messages.
local active_system_run

local function dispatch_system(it)
  const run = active_system_run
  if not run or it.world ~= run.world then
    return
  end
  const world = run.data
  const system = world.systems[tostring(it.system)]
  if not system then
    return
  end
  const buffers = run.buffers[system]
  if buffers == false then
    return
  end
  const previous_iterator = world.system_iterator
  world.system_iterator = it
  const ok, result = pcall(iterate_rows, it, system.out_fields, world.component_ctypes,
    system.callback, system.options, buffers, true)
  world.system_iterator = previous_iterator
  if not ok then
    run.buffers[system] = false -- Skip the system's remaining batches this call.
    local errors = run.errors
    errors[#errors + 1] = result or false
  elseif not buffers then
    run.buffers[system] = result
  end
end

const system_callback = ffi.cast('ecs_iter_action_t', dispatch_system)

local function prune_systems(world)
  const systems = worlds[world].systems
  for key, system in pairs(systems) do
    const native = ffi.C.ecs_is_alive(world, system.entity) and ffi.C.ecs_system_get(world, system.entity)
    if not native or native == nil or native.action ~= system_callback then
      systems[key] = nil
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
  const run = { world = world, data = data, buffers = {}, errors = {} }
  const previous = active_system_run
  active_system_run = run
  data.running_systems = true
  const ok, result = pcall(call_systems_native, fn, world, ...)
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

const include_system_entities = { include_entities = true }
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
  const native = ffi.C.ecs_system_get(world, entity)
  -- Boxed uint64 IDs need string keys for lookup by value.
  worlds[world].systems[tostring(entity)] = {
    entity = entity,
    callback = callback,
    options = include_entities and include_system_entities or nil,
    out_fields = query_out_fields(native.query),
  }
  return entity
end

local function check_component_layout(world, component, ctype)
  local info = ffi.C.ecs_get_type_info(world, component)
  -- Flecs component records are indexed without generation bits.
  if info == nil or info.component ~= component or info.size ~= ctype.size or info.alignment ~= ctype.alignment then
    error('Component native layout does not match its Lua type.', 3)
  end
end

const world_info_mt = {
  __tostring = function (self)
    local buf = buffer.new()

    buf:put 'Last component id: '
    buf:put(self.last_component_id)
    buf:put '\nDelta time raw: '
    buf:put(self.delta_time_raw)
    buf:put '\nDelta time: '
    buf:put(self.delta_time)
    buf:put '\nTime scale: '
    buf:put(self.time_scale)
    buf:put '\nTarget fps: '
    buf:put(self.target_fps)
    buf:put '\nFrame time total: '
    buf:put(self.frame_time_total)
    buf:put '\nSystem time total: '
    buf:put(self.system_time_total)
    buf:put '\nEmit time total: '
    buf:put(self.emit_time_total)
    buf:put '\nMerge time total: '
    buf:put(self.merge_time_total)
    buf:put '\nRematch time total: '
    buf:put(self.rematch_time_total)
    buf:put '\nWorld time total: '
    buf:put(self.world_time_total)
    buf:put '\nWorld time total raw: '
    buf:put(self.world_time_total_raw)
    buf:put '\nFrame count total: '
    buf:put(self.frame_count_total)
    buf:put '\nMerge count total: '
    buf:put(self.merge_count_total)
    buf:put '\nEval comp monitors total: '
    buf:put(self.eval_comp_monitors_total)
    buf:put '\nRematch count total: '
    buf:put(self.rematch_count_total)
    buf:put '\nId create total: '
    buf:put(self.id_create_total)
    buf:put '\nId delete total: '
    buf:put(self.id_delete_total)
    buf:put '\nTable create total: '
    buf:put(self.table_create_total)
    buf:put '\nTable delete total: '
    buf:put(self.table_delete_total)
    buf:put '\nPipeline build count total: '
    buf:put(self.pipeline_build_count_total)
    buf:put '\nSystems ran total: '
    buf:put(self.systems_ran_total)
    buf:put '\nObservers ran total: '
    buf:put(self.observers_ran_total)
    buf:put '\nQueries ran total: '
    buf:put(self.queries_ran_total)
    buf:put '\nTag id count: '
    buf:put(self.tag_id_count)
    buf:put '\nComponent id count: '
    buf:put(self.component_id_count)
    buf:put '\nPair id count: '
    buf:put(self.pair_id_count)
    buf:put '\nTable count: '
    buf:put(self.table_count)
    buf:put('\nCreation time:')
    buf:put(self.creation_time)
    buf:put '\nCommand add count: '
    buf:put(self.cmd.add_count)
    buf:put '\nCommand remove count: '
    buf:put(self.cmd.remove_count)
    buf:put '\nCommand delete count: '
    buf:put(self.cmd.delete_count)
    buf:put '\nCommand clear count: '
    buf:put(self.cmd.clear_count)
    buf:put '\nCommand set count: '
    buf:put(self.cmd.set_count)
    buf:put '\nCommand ensure count: '
    buf:put(self.cmd.ensure_count)
    buf:put '\nCommand modified count: '
    buf:put(self.cmd.modified_count)
    buf:put '\nCommand discard count: '
    buf:put(self.cmd.discard_count)
    buf:put '\nCommand event count: '
    buf:put(self.cmd.event_count)
    buf:put '\nCommand other count: '
    buf:put(self.cmd.other_count)
    buf:put '\nCommand batched entity count: '
    buf:put(self.cmd.batched_entity_count)
    buf:put '\nCommand batched command count: '
    buf:put(self.cmd.batched_command_count)
    buf:put '\nName prefix: '
    if self.name_prefix == nil then
      buf:put '(null)'
    else
      buf:put(self.name_prefix)
    end

    return buf:get()
  end,
  __metatable = false,
}

-- Keep native pointers, references, and arrays behind the API boundary.
-- Explicit field lists prevent a future pointer field from leaking by default.
const world_info_fields = {
  'last_component_id',
  'delta_time_raw',
  'delta_time',
  'time_scale',
  'target_fps',
  'frame_time_total',
  'system_time_total',
  'emit_time_total',
  'merge_time_total',
  'rematch_time_total',
  'world_time_total',
  'world_time_total_raw',
  'frame_count_total',
  'merge_count_total',
  'eval_comp_monitors_total',
  'rematch_count_total',
  'id_create_total',
  'id_delete_total',
  'table_create_total',
  'table_delete_total',
  'pipeline_build_count_total',
  'systems_ran_total',
  'observers_ran_total',
  'queries_ran_total',
  'tag_id_count',
  'component_id_count',
  'pair_id_count',
  'table_count',
  'creation_time',
}
const world_command_fields = {
  'add_count',
  'remove_count',
  'delete_count',
  'clear_count',
  'set_count',
  'ensure_count',
  'modified_count',
  'discard_count',
  'event_count',
  'other_count',
  'batched_entity_count',
  'batched_command_count',
}
const world_stats_fields = {
  entities = {
    'count',
    'not_alive_count',
  },
  components = {
    'tag_count',
    'component_count',
    'pair_count',
    'type_count',
    'create_count',
    'delete_count',
  },
  tables = {
    'count',
    'empty_count',
    'create_count',
    'delete_count',
  },
  queries = {
    'query_count',
    'observer_count',
    'system_count',
  },
  commands = {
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
  frame = {
    'frame_count',
    'merge_count',
    'rematch_count',
    'pipeline_build_count',
    'systems_ran',
    'observers_ran',
    'event_emit_count',
  },
  performance = {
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
  memory = {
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
  http = {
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

-- Try to ensure stuff doesn't silently break or at least don't introduce a memory bug with a Flecs update.
assert(ffi.sizeof(ecs_metric_t().counter.value) == 480, 'The size of ecs_counter_t changed, please update the code!')
-- A single value of the counter is currently a double (size 8).
const ECS_STAT_WINDOW = 480 / 8

local function copy_fields(source, fields)
  local result = {}
  for i = 1, #fields do
    local field = fields[i]
    result[field] = source[field]
  end
  return result
end

local function copy_samples(source)
  local result = {}
  for i = 0, ECS_STAT_WINDOW - 1 do
    result[i] = source[i]
  end
  return result
end

local function copy_gauge(source)
  return {
    avg = copy_samples(source.avg),
    min = copy_samples(source.min),
    max = copy_samples(source.max),
  }
end

local function copy_stats(source)
  local result = {}
  for group, fields in pairs(world_stats_fields) do
    local metrics = {}
    for i = 1, #fields do
      local field = fields[i]
      local metric = source[group][field]
      local gauge = copy_gauge(metric.gauge)
      metrics[field] = {
        gauge = gauge,
        counter = {
          rate = gauge,
          value = copy_samples(metric.counter.value),
        },
      }
    end
    result[group] = metrics
  end
  return result
end

const function make_stats_sample_type()
  local declarations = {}
  local groups = {}
  for group, fields in pairs(world_stats_fields) do
    local metrics = {}
    for i = 1, #fields do
      local field = fields[i]
      local prefix = group .. '_' .. field
      local names = {
        field = field,
        avg = prefix .. '_avg',
        min = prefix .. '_min',
        max = prefix .. '_max',
        value = prefix .. '_value',
      }
      metrics[i] = names
      declarations[#declarations + 1] =
        'double ' .. names.avg .. ', ' .. names.min .. ', ' .. names.max .. ', ' .. names.value .. ';'
    end
    groups[group] = metrics
  end
  return ffi.typeof('struct { ' .. table.concat(declarations, ' ') .. ' }'), groups
end

const stats_sample_t, stats_sample_fields = make_stats_sample_type()

const function copy_stat_sample(source, sample, t)
  for group, metrics in pairs(stats_sample_fields) do
    local source_group = source[group]
    for i = 1, #metrics do
      local names = metrics[i]
      local metric = source_group[names.field]
      local gauge = metric.gauge
      sample[names.avg] = gauge.avg[t]
      sample[names.min] = gauge.min[t]
      sample[names.max] = gauge.max[t]
      sample[names.value] = metric.counter.value[t]
    end
  end
end

const stats = setmetatable({}, { __mode = 'k' })

const function get_stats_data(view)
  local stats_data = stats[view]
  if not stats_data then
    error('Invalid stats object.', 3)
  end
  return stats_data
end

const function record_stats(view, stats_data)
  local raw = stats_data.raw
  ffi.C.ecs_world_stats_get(stats_data.world, raw)

  local t = raw.t
  local samples = stats_data.samples
  local sample = samples[t]
  if not sample then
    sample = stats_sample_t()
    samples[t] = sample
  end
  copy_stat_sample(raw, sample, t)

  local count = math.min(stats_data.sample_count + 1, ECS_STAT_WINDOW)
  stats_data.sample_count = count

  -- Only publish samples from the private pool, regardless of edits to the history table.
  local history = stats_data.history
  for i = 1, count do
    rawset(history, i, samples[(t - i + 1) % ECS_STAT_WINDOW])
  end
  rawset(view, 'history', history)
end

const world_stats_mt = {
  __index = {
    update = function (self)
      record_stats(self, get_stats_data(self))
    end,
    snapshot = function (self)
      return copy_stats(get_stats_data(self).raw)
    end,
  },
  __tostring = function (view)
    local self = get_stats_data(view).raw
    local t = self.t

    local buf = buffer.new()

    buf:put 'Entities count:'
    buf:put(self.entities.count.counter.value[t])
    buf:put '\nEntities not alive count:'
    buf:put(self.entities.not_alive_count.counter.value[t])
    buf:put '\nComponents tag count:'
    buf:put(self.components.tag_count.counter.value[t])
    buf:put '\nComponents component count:'
    buf:put(self.components.component_count.counter.value[t])
    buf:put '\nComponents pair count:'
    buf:put(self.components.pair_count.counter.value[t])
    buf:put '\nComponents type count:'
    buf:put(self.components.type_count.counter.value[t])
    buf:put '\nComponents create count:'
    buf:put(self.components.create_count.counter.value[t])
    buf:put '\nComponents delete count:'
    buf:put(self.components.delete_count.counter.value[t])
    buf:put '\nTables count:'
    buf:put(self.tables.count.counter.value[t])
    buf:put '\nTables empty count:'
    buf:put(self.tables.empty_count.counter.value[t])
    buf:put '\nTables create count:'
    buf:put(self.tables.create_count.counter.value[t])
    buf:put '\nTables delete count:'
    buf:put(self.tables.delete_count.counter.value[t])
    buf:put '\nQueries query count:'
    buf:put(self.queries.query_count.counter.value[t])
    buf:put '\nQueries observer count:'
    buf:put(self.queries.observer_count.counter.value[t])
    buf:put '\nQueries system count:'
    buf:put(self.queries.system_count.counter.value[t])
    buf:put '\nCommands add count:'
    buf:put(self.commands.add_count.counter.value[t])
    buf:put '\nCommands remove count:'
    buf:put(self.commands.remove_count.counter.value[t])
    buf:put '\nCommands delete count:'
    buf:put(self.commands.delete_count.counter.value[t])
    buf:put '\nCommands clear count:'
    buf:put(self.commands.clear_count.counter.value[t])
    buf:put '\nCommands set count:'
    buf:put(self.commands.set_count.counter.value[t])
    buf:put '\nCommands ensure count:'
    buf:put(self.commands.ensure_count.counter.value[t])
    buf:put '\nCommands modified count:'
    buf:put(self.commands.modified_count.counter.value[t])
    buf:put '\nCommands other count:'
    buf:put(self.commands.other_count.counter.value[t])
    buf:put '\nCommands discard count:'
    buf:put(self.commands.discard_count.counter.value[t])
    buf:put '\nCommands batched entity count:'
    buf:put(self.commands.batched_entity_count.counter.value[t])
    buf:put '\nCommands batched count:'
    buf:put(self.commands.batched_count.counter.value[t])
    buf:put '\nFrame frame count:'
    buf:put(self.frame.frame_count.counter.value[t])
    buf:put '\nFrame merge count:'
    buf:put(self.frame.merge_count.counter.value[t])
    buf:put '\nFrame rematch count:'
    buf:put(self.frame.rematch_count.counter.value[t])
    buf:put '\nFrame pipeline build count:'
    buf:put(self.frame.pipeline_build_count.counter.value[t])
    buf:put '\nFrame systems ran:'
    buf:put(self.frame.systems_ran.counter.value[t])
    buf:put '\nFrame observers ran:'
    buf:put(self.frame.observers_ran.counter.value[t])
    buf:put '\nFrame event emit count:'
    buf:put(self.frame.event_emit_count.counter.value[t])
    buf:put '\nPerformance world time raw:'
    buf:put(self.performance.world_time_raw.counter.value[t])
    buf:put '\nPerformance world time:'
    buf:put(self.performance.world_time.counter.value[t])
    buf:put '\nPerformance frame time:'
    buf:put(self.performance.frame_time.counter.value[t])
    buf:put '\nPerformance system time:'
    buf:put(self.performance.system_time.counter.value[t])
    buf:put '\nPerformance emit time:'
    buf:put(self.performance.emit_time.counter.value[t])
    buf:put '\nPerformance merge time:'
    buf:put(self.performance.merge_time.counter.value[t])
    buf:put '\nPerformance rematch time:'
    buf:put(self.performance.rematch_time.counter.value[t])
    buf:put '\nPerformance fps:'
    buf:put(self.performance.fps.counter.value[t])
    buf:put '\nPerformance delta time:'
    buf:put(self.performance.delta_time.counter.value[t])
    buf:put '\nMemory alloc count:'
    buf:put(self.memory.alloc_count.counter.value[t])
    buf:put '\nMemory realloc count:'
    buf:put(self.memory.realloc_count.counter.value[t])
    buf:put '\nMemory free count:'
    buf:put(self.memory.free_count.counter.value[t])
    buf:put '\nMemory outstanding alloc count:'
    buf:put(self.memory.outstanding_alloc_count.counter.value[t])
    buf:put '\nMemory block alloc count:'
    buf:put(self.memory.block_alloc_count.counter.value[t])
    buf:put '\nMemory block free count:'
    buf:put(self.memory.block_free_count.counter.value[t])
    buf:put '\nMemory block outstanding alloc count:'
    buf:put(self.memory.block_outstanding_alloc_count.counter.value[t])
    buf:put '\nMemory stack alloc count:'
    buf:put(self.memory.stack_alloc_count.counter.value[t])
    buf:put '\nMemory stack free count:'
    buf:put(self.memory.stack_free_count.counter.value[t])
    buf:put '\nMemory stack outstanding alloc count:'
    buf:put(self.memory.stack_outstanding_alloc_count.counter.value[t])
    buf:put '\nHTTP request received count:'
    buf:put(self.http.request_received_count.counter.value[t])
    buf:put '\nHTTP request invalid count:'
    buf:put(self.http.request_invalid_count.counter.value[t])
    buf:put '\nHTTP request handled ok count:'
    buf:put(self.http.request_handled_ok_count.counter.value[t])
    buf:put '\nHTTP request handled error count:'
    buf:put(self.http.request_handled_error_count.counter.value[t])
    buf:put '\nHTTP request not handled count:'
    buf:put(self.http.request_not_handled_count.counter.value[t])
    buf:put '\nHTTP request preflight count:'
    buf:put(self.http.request_preflight_count.counter.value[t])
    buf:put '\nHTTP send ok count:'
    buf:put(self.http.send_ok_count.counter.value[t])
    buf:put '\nHTTP send error count:'
    buf:put(self.http.send_error_count.counter.value[t])
    buf:put '\nHTTP busy count:'
    buf:put(self.http.busy_count.counter.value[t])

    return buf:get()
  end,
  __metatable = false,
}

const cache_options = {
  default = ffi.C.EcsQueryCacheDefault,
  auto = ffi.C.EcsQueryCacheAuto,
  all = ffi.C.EcsQueryCacheAll,
  none = ffi.C.EcsQueryCacheNone,
}

-- This function rejects unknown options. It is meant as a programming aid rather than a security check.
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

-- TODO: Is exposing a raw ecs_world_t* secure?? Arithmetic is not allowed since it's an incomplete type tho.
ffi.metatype('ecs_world_t', {
  __index = {
    is_fini = function (self)
      return ffi.C.ecs_is_fini(self)
    end,
    info = function (self)
      local info = ffi.C.ecs_get_world_info(self)
      local result = copy_fields(info, world_info_fields)
      result.cmd = copy_fields(info.cmd, world_command_fields)
      if info.name_prefix ~= nil then
        result.name_prefix = ffi.string(info.name_prefix)
      end
      return setmetatable(result, world_info_mt)
    end,
    stats = function (self)
      local result = setmetatable({}, world_stats_mt)
      local stats_data = {
        raw = ecs_world_stats_t(),
        world = self,
        samples = {},
        history = {},
        sample_count = 0,
      }
      stats[result] = stats_data
      record_stats(result, stats_data)
      return result
    end,
    dim = function (self, entity_count)
      check_world_mutation(self)
      ffi.C.ecs_dim(self, entity_count)
    end,
    quit = function (self)
      ffi.C.ecs_quit(self)
    end,
    should_quit = function (self)
      return ffi.C.ecs_should_quit(self)
    end,
    progress = function (self, delta_time)
      return run_systems(self, ffi.C.ecs_progress, delta_time or 0)
    end,
    run = function (self, system, delta_time)
      if not is_entity(system) or not ffi.C.ecs_is_alive(self, system) or ffi.C.ecs_system_get(self, system) == nil then
        error('Expected a live system entity.', 2)
      end
      return run_systems(self, ffi.C.ecs_run, system, delta_time or 0, nil)
    end,
    get_pipeline = function (self)
      return ffi.C.ecs_get_pipeline(self)
    end,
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
    get_interval = function (self, timer)
      return ffi.C.ecs_get_interval(self, timer)
    end,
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
    get_flags = function (self)
      return ffi.C.ecs_world_get_flags(self)
    end,
    measure_frame_time = function (self, enable)
      ffi.C.ecs_measure_frame_time(self, enable)
    end,
    measure_system_time = function (self, enable)
      ffi.C.ecs_measure_system_time(self, enable)
    end,
    set_target_fps = function (self, fps)
      ffi.C.ecs_set_target_fps(self, fps)
    end,
    set_default_query_flags = function (self, flags)
      ffi.C.ecs_set_default_query_flags(self, flags)
    end,
    new = function (self, arg1, arg2)
      check_world_mutation(self)
      local entity
      local name

      if not arg1 and not arg2 then
        --  entity | name(string)
        entity = ffi.C.ecs_new(self)
      elseif arg2 then
        if is_entity(arg1) then
          -- entity, name (string)
          entity = arg1
          if type(arg2) == 'string' then
            name = arg2
          else
            error('Expected a name after the entity.', 2)
          end
        else
          error('Expected an entity ID followed by a name.', 2)
        end
      elseif arg1 then
        -- name (string)
        if type(arg1) ~= 'string' then
          error('Expected a name.', 2)
        end
        name = arg1
      end

      if entity and name and ffi.C.ecs_is_alive(self, entity) then
        local existing = ffi.C.ecs_get_name(self, entity)
        if existing ~= nil then
          if ffi.string(existing) == name then
            return entity
          end

          error('Entity redefined with a different name.', 2)
        end
      end

      if (not entity or entity == 0) and name then
        entity = ffi.C.ecs_lookup(self, name)
        if entity and entity ~= 0 then
          return entity
        end
      end

      -- Create an entity, the following functions will take the same ID.
      if (not entity or entity == 0) and name then
        entity = ffi.C.ecs_new(self)
      end

      if (entity and entity ~= 0) and not ffi.C.ecs_is_alive(self, entity) then
        ffi.C.ecs_make_alive(self, entity)
      end

      local scope = ffi.C.ecs_get_scope(self)
      if scope ~= 0 then
        ecs_add_pair(self, entity, ffi.C.EcsChildOf, scope)
      end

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
      local path = ecs_get_path(self, entity)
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
    owns = function (self, entity, id)
      return ffi.C.ecs_owns_id(self, entity, id)
    end,
    is_alive = function (self, entity)
      return ffi.C.ecs_is_alive(self, entity)
    end,
    is_valid = function (self, entity)
      return ffi.C.ecs_is_valid(self, entity)
    end,
    alive = function (self, entity)
      local ret = ffi.C.ecs_get_alive(self, entity)
      return ret
    end,
    make_alive = function (self, entity)
      check_world_mutation(self)
      ffi.C.ecs_make_alive(self, entity)
    end,
    exists = function (self, entity)
      return ffi.C.ecs_exists(self, entity)
    end,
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
    count = function (self, entity)
      return ffi.C.ecs_count_id(self, entity)
    end,
    delete_children = function (self, parent)
      check_world_mutation(self)
      ffi.C.ecs_delete_with(self, ecs_pair(ffi.C.EcsChildOf, parent))
      prune_systems(self)
    end,
    parent = function (self, entity)
      local ret = ffi.C.ecs_get_target(self, entity, ffi.C.EcsChildOf, 0)
      return ret
    end,
    is_component_enabled = function (self, entity, component)
      return ffi.C.ecs_is_enabled_id(self, entity, component)
    end,
    pair = function (predicate, object)
      return ecs_pair(predicate, object)
    end,
    is_pair = function (id)
      return ECS_IS_PAIR(id)
    end,
    pair_target = function (self, pair)
      return ecs_pair_target(self, pair)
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
      check_world_mutation(self)
      if ffi.C.ecs_lookup(self, name) ~= 0 then
        error('Component already exists.', 2)
      end

      local component = ffi.C.ecs_entity_init(self, ecs_entity_desc_t({ use_low_id = true }))
      if component == 0 then
        return
      end
      ffi.C.ecs_set_name(self, component, name)
      if ffi.C.ecs_meta_from_desc(self, component, ffi.C.EcsEnumType, description) ~= 0 then
        error('Invalid descriptor.', 2)
      end

      init_scope(self, component)
      return component
    end,
    new_bitmask = function (self, name, description)
      check_world_mutation(self)
      if ffi.C.ecs_lookup(self, name) ~= 0 then
        error('Component already exists.', 2)
      end

      local component = ffi.C.ecs_entity_init(self, ecs_entity_desc_t({ use_low_id = true }))
      if component == 0 then
        return
      end
      ffi.C.ecs_set_name(self, component, name)
      if ffi.C.ecs_meta_from_desc(self, component, ffi.C.EcsBitmaskType, description) ~= 0 then
        error('Invalid descriptor.', 2)
      end

      init_scope(self, component)
      return component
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
    new_struct = function (self, name, description)
      check_world_mutation(self)
      check_c_identifier(name)

      if ffi.C.ecs_lookup(self, name) ~= 0 then
        error('Component already exists.', 2)
      end

      local fields, struct = parse_struct(description)
      local ctype = {
        struct = struct,
        ptr = ffi.typeof('$*', struct),
        size = ffi.sizeof(struct),
        alignment = ffi.alignof(struct),
      }
      local descriptor = ecs_struct_desc_t()
      for i = 1, #fields do
        local field = fields[i]
        descriptor.members[i - 1].name = field.name
        descriptor.members[i - 1].type = field.scalar.id
      end

      local component = ffi.C.ecs_entity_init(self, ecs_entity_desc_t({ use_low_id = true }))
      if component == 0 then
        return
      end
      ffi.C.ecs_set_name(self, component, name)
      descriptor.entity = component
      local success, error_message = pcall(function()
        if ffi.C.ecs_struct_init(self, descriptor) == 0 then
          error('Invalid descriptor.')
        end
        check_component_layout(self, component, ctype)
        local data = ffi.C.ecs_get_id(self, component, ffi.C.FLECS_IDEcsStructID_)
        if data == nil then
          error('Missing native struct layout.')
        end
        local members = ffi.cast('const EcsStruct*', data).members
        if members.count ~= #fields then
          error('Component field count does not match its Lua type.')
        end
        local native_fields = ffi.cast('const ecs_member_t*', members.array)
        for i = 1, #fields do
          local field = fields[i]
          local native = native_fields[i - 1]
          if native.type ~= field.scalar.id or native.count ~= 0 or
            native.offset ~= ffi.offsetof(struct, field.name) then
            error('Component field layout does not match its Lua type.')
          end
        end
      end)
      if not success then
        ffi.C.ecs_delete(self, component)
        error(error_message, 2)
      end
      local component_ctypes = worlds[self].component_ctypes
      -- In LuaJIT, uint64_t is boxed in a cdata object. And every time you make a new uint64_t by any means,
      -- you get a different cdata object, which counts as a different table index!
      -- Therefore, the quick, easy and correct (tho maybe not performant) workaround is
      -- to convert the component ID to string and use that instead.
      -- https://luajit.org/ext_ffi_semantics.html#cdata_key
      component_ctypes[tostring(component)] = ctype

      ffi.metatype(struct, {
        __tostring = function (this)
          check_component_layout(self, component, ctype)
          local ptr = ffi.C.ecs_ptr_to_expr(self, component, this)
          if ptr == nil then
            error('Component serialization failed.', 2)
          end
          local result = ffi.string(ptr)
          ffi.C.ecs_os_api.free_(ptr)
          return result
        end
      })

      init_scope(self, component)
      return component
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
        local scope = ffi.C.ecs_get_scope(self)
        if scope ~= 0 then
          ecs_add_pair(self, entity, ffi.C.EcsChildOf, scope)
        end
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
    -- For safety, this function always returns a new struct initialized with the component's value.
    -- Client code should have no access to pointers, references, or arrays.
    -- And, since we're returning a copy here, there's no need for a get_mut function.
    get = function (self, entity, component)
      local ctype = worlds[self].component_ctypes[tostring(component)]
      if not ctype or not ffi.C.ecs_is_alive(self, entity) then
        return nil
      end

      check_component_layout(self, component, ctype)
      local data = ffi.C.ecs_get_id(self, entity, component)
      if data == nil then
        return nil
      end
      return ctype.struct(ffi.cast(ctype.ptr, data)[0])
    end,
    -- TODO: Get ref.
    set = function (self, entity, component, value)
      if not value then
        error('Value must not be nil', 2)
      end
      local ctype = worlds[self].component_ctypes[tostring(component)]
      if not ctype then
        error('Component ' .. self:name(component, true) .. " does not exist or it's missing serialization data.", 2)
      end

      if type(value) == 'table' then
        value = ctype.struct(value)
      elseif type(value) ~= 'cdata' or ffi.typeof(value) ~= ctype.struct then
        error('Expected a table initializer or a value of the exact component type.', 2)
      end
      -- Check after constructing the initializer, before reading its bytes.
      check_world_mutation(self)
      check_component_layout(self, component, ctype)
      ffi.C.ecs_set_id(self, entity, component, ctype.size, value)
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
      if not value then
        error('Value must not be nil', 2)
      end
      self:set(component, component, value)
    end,
    query = function (self, query, options)
      check_options(options, world_query_options)
      const result = query_handle()
      const query_description = ecs_query_desc_t_vla(1)
      query_description[0].expr = query
      query_description[0].cache_kind = cache_options[options?.cached] or ffi.C.EcsQueryCacheDefault

      check_world_mutation(self)
      const query = ffi.C.ecs_query_init(self, query_description)
      if query == nil then
        error('Failed to create query.', 2)
      end

      queries[string.format('%p', result)] = {
        world = self,
        query = query,
        entity = query.entity,
        out_fields = query_out_fields(query),
      }
      return ffi.gc(result, finish_query), query.entity ~= 0 and query.entity or nil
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
  __metatable = nil,
})

local function register_world(world)
  worlds[world] = {
    component_ctypes = {},
    iterators = {},
    systems = {},
  }
  return world
end

local function finish_world(world)
  -- Live queries pin the world during GC. At lua_close it can finalize first.
  const world_data = worlds[world]
  if world_data then
    for it in pairs(world_data.iterators) do
      finish_iterator(world_data, it, false)
    end
    for key, data in pairs(queries) do
      if rawequal(data.world, world) then
        queries[key] = nil
        release_query(data)
      end
    end
  end
  worlds[world] = nil
  ffi.C.ecs_fini(world)
end

local ret = {}

function ret.init()
  return ffi.gc(register_world(ffi.C.ecs_init()), finish_world)
end

return ret
