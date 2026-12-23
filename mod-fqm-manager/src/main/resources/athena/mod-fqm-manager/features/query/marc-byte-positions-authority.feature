@parallel=false
Feature: FQM API: Query and retrieve MARC authority Leader and 008 byte positions in composite_authority_details

  # TestRail C1632082 (FAT-29029). Steps 1-12 are here; step 13 (Lists export) is in mod-lists
  # export-marc-byte-positions.feature.
  # Seed data: marc_authority_records_ldr_008.mrc (A1-A6), imported with a job profile that matches on 010 $a (update on
  # match, create on non-match). The authorities are deleted after the scenario.
  # Blanks are written and shown as \ (MODFQMMGR-1234); # and spaces are rejected. Leader positions past 22 are
  # rejected with 400 Bad Request (MODFQMMGR-1234, "Reject Leader positions past 22").
  #
  # Every query except the rejection steps (9, 10 (a)-(b), 11 (a)-(b)) is narrowed to the 6 seeded authorities with
  # {"$and": [<query>, {"authority.id": {"$in": [<A1-A6 ids>]}}]}.
  # Match failures don't stop the scenario, so one run reports every failing step.

  Background:
    * url baseUrl
    * callonce login testUser
    * configure headers = { 'Content-Type': 'application/json', 'x-okapi-token': '#(okapitoken)', 'x-okapi-tenant': '#(testTenant)', 'Accept': '*/*' }
    * def util = 'classpath:athena/mod-fqm-manager/features/util/marc-positions/'
    * def seed = callonce read(util + 'seed-marc-positions.feature@SeedAuthorities')
    * def ids = seed.authorityIds
    * def h = call read(util + 'marc-positions-helpers.js')
    * configure afterScenario = function() { karate.call(util + 'seed-marc-positions.feature@DeleteAuthorities', { authorityIds: ids }) }

    * def entityTypeId = '04faac48-588d-41ac-8187-8309808f5f2b'
    * def idField = 'authority.id'
    * def seededIds = karate.valuesOf(ids)
    * def run = function(query, fields) { return karate.call(util + 'run-position-query.feature@Query', { entityTypeId: entityTypeId, query: query, fields: fields || [], idField: idField, ids: seededIds }) }
    * def rejected = function(query) { return karate.call(util + 'run-position-query.feature@ExpectRejected', { entityTypeId: entityTypeId, query: query, idField: idField, ids: seededIds, narrowQuery: false }) }
    * def notRejected = function(queries) { return karate.filter(queries, function(q) { return !rejected(q).rejected }) }
    * def rejectedAs = function(query, narrow) { return karate.call(util + 'run-position-query.feature@ExpectRejected', { entityTypeId: entityTypeId, query: query, idField: idField, ids: seededIds, narrowQuery: narrow }) }
    * def badRequest = function(query) { return rejectedAs(query, true).submitStatus == 400 }
    # The spec's "Use \ for a blank" message is only in the service log; the API failureReason is the generic "FQL Query ... is invalid".
    * def blankRejected = function(query, narrow) { return rejectedAs(query, narrow).rejected }
    * def records = function(result) { return h.recordsOf(result.content, idField, ids) }
    * def column = function(result, name, labels) { return h.columnOf(result.content, idField, ids, name, labels) }
    * def cond = function(field, op, value) { var q = {}; q[field] = {}; q[field][op] = value; return q }

  @C1632082
  Scenario: C1632082 Query and retrieve MARC authority Leader and 008 byte positions in composite_authority_details
    * configure continueOnStepFailure = { enabled: true, continueAfter: false, keywords: ['match'] }

    # Step 1: a leader position is queryable and added to the results as its own column, holding only that position.
    # (The "MARC LDR/05" label isn't part of the query API response; the export in step 13 checks position labels.)
    * def r = run({ "marc_authority.marc_ldr_p05": { "$eq": "c" } })
    * match r.status == 'SUCCESS'
    * match records(r) == ['A2']
    * match column(r, 'marc_authority.marc_ldr_p05', ['A2']) == { A2: ['c'] }

    # Step 2: a leader range, including a blank at 18
    * def r = run({ "marc_authority.marc_ldr_p17_18": { "$eq": "nc" } })
    * match records(r) == ['A1', 'A4', 'A5', 'A6']
    * match column(r, 'marc_authority.marc_ldr_p17_18', ['A1', 'A4', 'A5', 'A6']) == { A1: ['nc'], A4: ['nc'], A5: ['nc'], A6: ['nc'] }
    * def r = run({ "marc_authority.marc_ldr_p17_18": { "$eq": "n\\" } })
    * match records(r) == ['A3']
    * match column(r, 'marc_authority.marc_ldr_p17_18', ['A3']) == { A3: ['n\\'] }

    # Step 3: $nin and $empty
    * def r = run({ "marc_authority.marc_ldr_p05": { "$nin": ["c", "x"] } })
    * match records(r) == ['A1', 'A3', 'A4', 'A5', 'A6']
    * def r = run({ "marc_authority.marc_ldr_p05": { "$empty": true } })
    * match records(r) == []
    * def r = run({ "marc_authority.marc_ldr_p05": { "$empty": false } })
    * match records(r) == ['A1', 'A2', 'A3', 'A4', 'A5', 'A6']

    # Step 4: position 23 is rejected with 400 Bad Request, with $empty and with $eq
    * match badRequest({ "marc_authority.marc_ldr_p23": { "$empty": true } }) == true
    * match badRequest({ "marc_authority.marc_ldr_p23": { "$eq": "0" } }) == true

    # Step 5: 008 single position and range
    * def r = run({ "marc_authority.marc_008_p09": { "$eq": "a" } })
    * match records(r) == ['A1', 'A3', 'A4', 'A5']
    * match column(r, 'marc_authority.marc_008_p09', ['A1', 'A3', 'A4', 'A5']) == { A1: ['a'], A3: ['a'], A4: ['a'], A5: ['a'] }
    * def r = run({ "marc_authority.marc_008_p08_10": { "$eq": "baz" } })
    * match records(r) == ['A1', 'A4', 'A5']
    * match column(r, 'marc_authority.marc_008_p08_10', ['A1', 'A4', 'A5']) == { A1: ['baz'], A4: ['baz'], A5: ['baz'] }

    # Step 6: blanks inside an 008 range are queried and shown as \
    * def r = run({ "marc_authority.marc_008_p08_10": { "$eq": "\\a\\" } })
    * match records(r) == ['A3']
    * match column(r, 'marc_authority.marc_008_p08_10', ['A3']) == { A3: ['\\a\\'] }

    # Step 7: a short 008 has no value at a position past its end, so it gives [] like a missing 008
    * def r = run({ "marc_authority.marc_ldr_p05": { "$eq": "n" } }, ['marc_authority.marc_008_p33'])
    * match records(r) == ['A1', 'A3', 'A4', 'A5', 'A6']
    * match column(r, 'marc_authority.marc_008_p33', ['A1', 'A3', 'A4', 'A5', 'A6']) == { A1: ['a'], A3: ['n'], A4: ['a'], A5: [], A6: [] }

    # Step 8: a position past the 008's specified length is accepted and finds the overlong 008
    * def r = run({ "marc_authority.marc_008_p45": { "$eq": "z" } })
    * match r.status == 'SUCCESS'
    * match records(r) == ['A4']
    * def r = run({ "marc_authority.marc_008_p45": { "$empty": true } })
    * match records(r) == ['A1', 'A2', 'A3', 'A5', 'A6']
    * def r = run({ "marc_authority.marc_008_p45": { "$empty": false } })
    * match records(r) == ['A4']

    # Step 9: rejections (not narrowed)
    * match notRejected([cond('marc_authority.marc_ldr_p6', '$eq', 'n'), cond('marc_authority.marc_ldr_p05', '$starts_with', 'n'), cond('marc_authority.marc_008_p09', '$contains', 'a')]) == []

    # Step 10: # or a space in an 008 range is rejected; \ is accepted
    * match blankRejected(cond('marc_authority.marc_008_p08_10', '$eq', '#a#'), false) == true
    * match blankRejected(cond('marc_authority.marc_008_p08_10', '$eq', ' a '), false) == true
    * def r = run(cond('marc_authority.marc_008_p08_10', '$eq', '\\a\\'))
    * match records(r) == ['A3']

    # Step 11: # or a space in a whole 008 value is rejected; \ is accepted (A1 and A4 share a\ana at 008/23-27)
    * match blankRejected(cond('marc_authority.marc_008', '$contains', 'a#ana'), false) == true
    * match blankRejected(cond('marc_authority.marc_008', '$contains', 'a ana'), false) == true
    * def r = run(cond('marc_authority.marc_008', '$contains', 'a\\ana'))
    * match r.status == 'SUCCESS'
    * match records(r) == ['A1', 'A4']

    # Step 12: position fields are recognized at query time and are not listed on the entity type
    Given path 'entity-types', entityTypeId
    And param includeHidden = true
    When method GET
    Then status 200
    * def positionColumns = karate.filter(karate.jsonPath(response, '$.columns[*].name'), function(name) { return /marc_(ldr|\d{3})_p\d/i.test(name) })
    * match positionColumns == []

    * configure continueOnStepFailure = false
