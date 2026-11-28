local t = require('luatest')
local server = require('luatest.server')
local path = require('test.path')

local g = t.group('vector_unavailable')

g.before_all(function(cg)
    cg.server = server:new({
        env = {
            LUA_PATH = path.LUA_PATH .. ';' .. package.path,
            LUA_CPATH = package.cpath,
        },
    })
    cg.server:start()
end)

g.after_all(function(cg)
    cg.server:drop()
end)

g.test_lazy_dependencies_and_unsupported_error = function(cg)
    cg.server:exec(function(address)
        local uri = require('uri')
        local parsed = uri.parse(address)
        parsed.login, parsed.password = 'storage', 'storage'
        box.session.su('admin', box.schema.user.create, 'storage', {password = parsed.password})
        local uuid = box.info.uuid
        local replicaset = box.info.replicaset or box.info.cluster
        box.session.su('admin', require('vshard').storage.cfg, {sharding = {
            [replicaset.uuid] = {replicas = {
                [uuid] = {uri = uri.format(parsed, true), master = true},
            }},
        }}, uuid)
        local crud = require('crud')
        crud.init_router()
        box.session.su('admin', crud.init_storage, {async = false})
        t.assert_equals(rawget(_G, 'crud').vector_search, crud.vector_search)
        t.assert_type(rawget(_G, '_crud').vector_search, 'function')
        t.assert_equals(package.loaded['crud.vector_search.router'], nil)
        t.assert_equals(package.loaded['crud.vector_search.storage'], nil)
        local saved = box.internal.vector_icu_version
        box.internal.vector_icu_version = nil
        local rows, err = crud.vector_search('docs', 'vec', {1, 0}, {k = 1})
        box.internal.vector_icu_version = saved
        t.assert_equals(rows, nil)
        t.assert_equals(err.class_name, 'VectorSearchError')
        t.assert_str_contains(tostring(err), 'VECTOR support is required')
        t.assert_equals(package.loaded['crud.vector_search.router'], nil)
        rows, err = crud.vector_search({}, 'vec', {1, 0}, {k = 1})
        t.assert_equals(rows, nil)
        t.assert_str_contains(tostring(err), 'Invalid space')
    end, {cg.server.net_box_uri})
end
