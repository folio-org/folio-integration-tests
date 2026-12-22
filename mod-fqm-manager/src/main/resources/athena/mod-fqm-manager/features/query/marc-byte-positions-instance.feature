@parallel=false
Feature: FQM API: Query and retrieve MARC Leader and control field (006, 007, 008) byte positions in composite_instance_srs_bib

  # TestRail C1632083 (FAT-29029). Steps 1-10 are here; step 11 (Lists export) is in mod-lists
  # export-marc-byte-positions.feature.
  # Seed data: marc_bib_records_ldr_006-008.mrc (R1-R7), imported with "Default - Create instance and SRS MARC Bib",
  # plus F1, an instance with source FOLIO and no MARC record. The 006/007/008 steps (6-9) need MODFQMMGR-1224.
  #
  # Every query except the rejection step (9) is narrowed to the 8 seeded instances with
  # {"$and": [<query>, {"instance.id": {"$in": [<R1-R7 and F1 ids>]}}]}.
  # Match failures don't stop the scenario, so one run reports every failing step.

  Background:
    * url baseUrl
    * callonce login testUser
    * configure headers = { 'Content-Type': 'application/json', 'x-okapi-token': '#(okapitoken)', 'x-okapi-tenant': '#(testTenant)', 'Accept': '*/*' }
    * def util = 'classpath:athena/mod-fqm-manager/features/util/marc-positions/'
    * def seed = callonce read(util + 'seed-marc-positions.feature@SeedBibs')
    * def folio = callonce read(util + 'seed-marc-positions.feature@SeedFolioInstance')
    * def ids = karate.merge(seed.bibIds, { F1: folio.folioInstanceId })
    * def h = call read(util + 'marc-positions-helpers.js')

    * def entityTypeId = 'bce8ea43-1271-54ca-99ad-aa185e8b5b1b'
    * def idField = 'instance.id'
    * def seededIds = karate.valuesOf(ids)
    * def run = function(query, fields) { return karate.call(util + 'run-position-query.feature@Query', { entityTypeId: entityTypeId, query: query, fields: fields || [], idField: idField, ids: seededIds }) }
    * def rejected = function(query) { return karate.call(util + 'run-position-query.feature@ExpectRejected', { entityTypeId: entityTypeId, query: query, idField: idField, ids: seededIds, narrowQuery: false }) }
    * def notRejected = function(queries) { return karate.filter(queries, function(q) { return !rejected(q).rejected }) }
    * def records = function(result) { return h.recordsOf(result.content, idField, ids) }
    * def column = function(result, name, labels) { return h.columnOf(result.content, idField, ids, name, labels) }
    * def cond = function(field, op, value) { var q = {}; q[field] = {}; q[field][op] = value; return q }

  @C1632083
  Scenario: C1632083 Query and retrieve MARC Leader and control field (006, 007, 008) byte positions in composite_instance_srs_bib
    * configure continueOnStepFailure = { enabled: true, continueAfter: false, keywords: ['match'] }

    # Step 1: a leader position is queryable and added to the results as its own column, holding only that position.
    # (The "MARC LDR/06" label isn't part of the query API response; it is checked in the CSV header in step 11.)
    * def r = run({ "marc_bib.marc_ldr_p06": { "$eq": "m" } })
    * match r.status == 'SUCCESS'
    * match records(r) == ['R7']
    * match column(r, 'marc_bib.marc_ldr_p06', ['R7']) == { R7: ['m'] }

    # Step 2: leader ranges
    * def r = run({ "marc_bib.marc_ldr_p05_07": { "$eq": "cas" } })
    * match records(r) == ['R2']
    * def r = run({ "marc_bib.marc_ldr_p18_22": { "$eq": "i\\450" } })
    * match records(r) == ['R1', 'R4', 'R5', 'R6']

    # Step 3: $ne and $nin include F1, which has no MARC record and so no value
    * def step3Expected = { R1: ['a'], R2: ['a'], R3: ['a'], R4: ['a'], R5: ['a'], R6: ['a'], F1: [] }
    * def r = run({ "marc_bib.marc_ldr_p06": { "$ne": "m" } }, ['marc_bib.marc_ldr_p06'])
    * match records(r) == ['F1', 'R1', 'R2', 'R3', 'R4', 'R5', 'R6']
    * match column(r, 'marc_bib.marc_ldr_p06', ['R1', 'R2', 'R3', 'R4', 'R5', 'R6', 'F1']) == step3Expected
    * def r = run({ "marc_bib.marc_ldr_p06": { "$nin": ["m", "x"] } }, ['marc_bib.marc_ldr_p06'])
    * match records(r) == ['F1', 'R1', 'R2', 'R3', 'R4', 'R5', 'R6']
    * match column(r, 'marc_bib.marc_ldr_p06', ['R1', 'R2', 'R3', 'R4', 'R5', 'R6', 'F1']) == step3Expected

    # Step 4: $empty on a leader position - only the instance without a MARC record is empty
    * def r = run({ "marc_bib.marc_ldr_p06": { "$empty": true } })
    * match records(r) == ['F1']
    * def r = run({ "marc_bib.marc_ldr_p06": { "$empty": false } })
    * match records(r) == ['R1', 'R2', 'R3', 'R4', 'R5', 'R6', 'R7']

    # Step 5: position 23 is never stored
    * def r = run({ "marc_bib.marc_ldr_p23": { "$empty": true } })
    * match records(r) == ['F1', 'R1', 'R2', 'R3', 'R4', 'R5', 'R6', 'R7']
    * def r = run({ "marc_bib.marc_ldr_p23": { "$eq": "0" } })
    * match records(r) == []

    # Step 6: 008 single position, 008 range and 007 range
    * def r = run({ "marc_bib.marc_008_p06": { "$eq": "s" } })
    * match records(r) == ['R1', 'R3', 'R4', 'R5', 'R7']
    * def r = run({ "marc_bib.marc_008_p35_37": { "$eq": "eng" } })
    * match records(r) == ['R1', 'R4']
    * def r = run({ "marc_bib.marc_007_p00_01": { "$eq": "cr" } })
    * match records(r) == ['R7']

    # Step 7: repeated 006 - R2 is returned in one row, and each 006 occurrence returns its own value (a shared byte appears twice)
    * def r = run({ "marc_bib.marc_006_p00": { "$eq": "a" } })
    * match records(r) == ['R1', 'R2']
    * match karate.sizeOf(r.content) == 2
    * match column(r, 'marc_bib.marc_006_p00', ['R2']) == { R2: ['a', 'a'] }
    * def r = run({ "marc_bib.marc_006_p01": { "$eq": "x" } })
    * match records(r) == ['R2']
    * def r2Row = h.rowOf(r.content, idField, ids, 'R2')
    * match r2Row['marc_bib.marc_006_p01'] contains only ['x', 'y']

    # Step 8: 007 $empty; a short 008, a missing 008 and no MARC record all give []
    * def r = run({ "marc_bib.marc_007_p00": { "$empty": true } }, ['marc_bib.marc_008_p35_37'])
    * match records(r) == ['F1', 'R4', 'R5', 'R6']
    * match column(r, 'marc_bib.marc_008_p35_37', ['R4', 'R5', 'R6', 'F1']) == { R4: ['eng'], R5: [], R6: [], F1: [] }
    * def r = run({ "marc_bib.marc_007_p00": { "$empty": false } })
    * match records(r) == ['R1', 'R2', 'R3', 'R7']

    # Step 9: rejections (not narrowed)
    * match notRejected([cond('marc_bib.marc_ldr_p6', '$eq', 'a'), cond('marc_bib.marc_ldr_p06', '$starts_with', 'a'), cond('marc_bib.marc_008_p06', '$contains', 's')]) == []

    # Step 10: position fields are recognized at query time and are not listed on the entity type
    Given path 'entity-types', entityTypeId
    And param includeHidden = true
    When method GET
    Then status 200
    * def positionColumns = karate.filter(karate.jsonPath(response, '$.columns[*].name'), function(name) { return /marc_(ldr|\d{3})_p\d/i.test(name) })
    * match positionColumns == []

    * configure continueOnStepFailure = false
