@parallel=false
Feature: FQM API: Query and retrieve MARC Leader and control field (006, 007, 008) byte positions in simple_srs_record

  # TestRail C1632081 (FAT-29029). Steps 1-31 are here; step 32 (Lists export) is in mod-lists
  # export-marc-byte-positions.feature.
  # Seed data: marc_bib_records_ldr_006-008.mrc (R1-R7), imported with "Default - Create instance and SRS MARC Bib".
  # Blanks are written and shown as \ (MODFQMMGR-1234); # and spaces are rejected. Leader positions past 22 are
  # rejected with 400 Bad Request (MODFQMMGR-1234, "Reject Leader positions past 22").
  #
  # Every query except the rejection steps (15-19, 20 and 21 (a)-(b), 30c, 31a) is narrowed to the seeded records with
  # {"$and": [<query>, {"external_id": {"$in": [<R1-R7 instance ids>]}}]}.
  # Match failures don't stop the scenario, so one run reports every failing step.

  Background:
    * url baseUrl
    * callonce login testUser
    * configure headers = { 'Content-Type': 'application/json', 'x-okapi-token': '#(okapitoken)', 'x-okapi-tenant': '#(testTenant)', 'Accept': '*/*' }
    * def util = 'classpath:athena/mod-fqm-manager/features/util/marc-positions/'
    * def seed = callonce read(util + 'seed-marc-positions.feature@SeedBibs')
    * def ids = seed.bibIds
    * def h = call read(util + 'marc-positions-helpers.js')

    * def entityTypeId = 'd5449a05-fd57-45e5-9383-ea615246f6f9'
    * def idField = 'external_id'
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

  @C1632081
  Scenario: C1632081 Query and retrieve MARC Leader and control field (006, 007, 008) byte positions in simple_srs_record
    * configure continueOnStepFailure = { enabled: true, continueAfter: false, keywords: ['match'] }

    # Step 1: a leader position is queryable and added to the results as its own column, holding only that position.
    # (The "MARC LDR/06" label isn't part of the query API response; it is checked in the CSV header in step 32.)
    * def r = run({ "marc_ldr_p06": { "$eq": "m" } })
    * match r.status == 'SUCCESS'
    * match records(r) == ['R7']
    * match column(r, 'marc_ldr_p06', ['R7']) == { R7: ['m'] }

    # Step 2: values are matched case-insensitively
    * def r = run({ "marc_ldr_p06": { "$eq": "M" } })
    * match records(r) == ['R7']

    # Step 3: $ne, $in, $nin
    * def r = run({ "marc_ldr_p06": { "$ne": "m" } })
    * match records(r) == ['R1', 'R2', 'R3', 'R4', 'R5', 'R6']
    * def r = run({ "marc_ldr_p06": { "$in": ["m", "x"] } })
    * match records(r) == ['R7']
    * def r = run({ "marc_ldr_p06": { "$nin": ["m", "x"] } })
    * match records(r) == ['R1', 'R2', 'R3', 'R4', 'R5', 'R6']

    # Step 4: a blank is written \ (\\ in a string); # and a space are rejected
    * match rejectedAs({ "marc_ldr_p17": { "$eq": "#" } }, true).rejected == true
    * match rejectedAs({ "marc_ldr_p17": { "$eq": " " } }, true).rejected == true
    * def r = run({ "marc_ldr_p17": { "$eq": "\\" } })
    * match records(r) == ['R1', 'R3', 'R4', 'R5', 'R6']
    * match column(r, 'marc_ldr_p17', ['R1', 'R3', 'R4', 'R5', 'R6']) == { R1: ['\\'], R3: ['\\'], R4: ['\\'], R5: ['\\'], R6: ['\\'] }

    # Step 5: $empty on a stored leader position
    * def r = run({ "marc_ldr_p06": { "$empty": true } })
    * match records(r) == []
    * def r = run({ "marc_ldr_p06": { "$empty": false } })
    * match records(r) == ['R1', 'R2', 'R3', 'R4', 'R5', 'R6', 'R7']

    # Step 6: two leader positions combined with $and
    * def r = run({ "$and": [{ "marc_ldr_p06": { "$eq": "a" } }, { "marc_ldr_p07": { "$eq": "s" } }] })
    * match records(r) == ['R2']

    # Step 7: a range across stored columns; a value shorter than the range does not match
    * def r = run({ "marc_ldr_p05_07": { "$eq": "cas" } })
    * match records(r) == ['R2']
    * match column(r, 'marc_ldr_p05_07', ['R2']) == { R2: ['cas'] }
    * def r = run({ "marc_ldr_p05_07": { "$eq": "ca" } })
    * match records(r) == []

    # Step 8: (a) the whole stored leader (00-22) matches R1's actual leader; (b) all 24 characters, with position 23, are
    # rejected with 400 Bad Request since positions past 22 are not stored.
    * def r1Leader = seed.bibLeaders.R1.replace(/ /g, '\\')
    * def r = run(cond('marc_ldr_p00_22', '$eq', r1Leader.substring(0, 23)))
    * match records(r) == ['R1']
    * match badRequest(cond('marc_ldr_p00_23', '$eq', r1Leader)) == true

    # Step 9: $starts_with and $contains on a range
    * def r = run({ "marc_ldr_p05_07": { "$starts_with": "nm" } })
    * match records(r) == ['R7']
    * def r = run({ "marc_ldr_p05_07": { "$contains": "as" } })
    * match records(r) == ['R2']

    # Step 10: blanks inside a range
    * def r = run({ "marc_ldr_p18_19": { "$eq": "\\\\" } })
    * match records(r) == ['R3']
    * def r = run({ "marc_ldr_p17_19": { "$eq": "1\\c" } })
    * match records(r) == ['R7']

    # Step 11: position 23 is rejected with 400 Bad Request, with $empty and with $eq
    * match badRequest({ "marc_ldr_p23": { "$empty": true } }) == true
    * match badRequest({ "marc_ldr_p23": { "$eq": "0" } }) == true

    # Step 12: (a) a range past position 22 as a result field: the query succeeds and finds the 6 records, but fetching its
    # results and POST /query/contents both return 400; (b) rejected as a filter
    * def step13Records = ['R1', 'R3', 'R4', 'R5', 'R6', 'R7']
    * def step13Expected = { R1: ['a'], R3: ['a'], R4: ['a'], R5: ['a'], R6: ['a'], R7: ['m'] }
    * def contentIds = step13Records.map(function(label) { return [seed.bibRecordIds[label]] })
    * def step12Query = h.narrow({ "marc_ldr_p07": { "$eq": "m" } }, idField, seededIds)
    Given path 'query'
    And request { entityTypeId: '#(entityTypeId)', fqlQuery: '#(step12Query)', fields: ['external_id', 'marc_ldr_p20_30'] }
    When method POST
    Then status 201
    * def step12Id = response.queryId
    Given path 'query', step12Id
    And retry until response.status != 'QUEUED' && response.status != 'IN_PROGRESS'
    When method GET
    Then status 200
    * match response.status == 'SUCCESS'
    * match response.totalRecords == 6
    Given path 'query', step12Id
    And params { includeResults: true, limit: 100, offset: 0 }
    When method GET
    Then status 400
    * match karate.toString(response) contains 'beyond 22'
    Given path 'query', 'contents'
    And request { entityTypeId: '#(entityTypeId)', fields: ['external_id', 'marc_ldr_p20_30'], ids: '#(contentIds)' }
    When method POST
    Then status 400
    * match badRequest({ "marc_ldr_p20_30": { "$eq": "450" } }) == true

    # Step 13: a position requested only as a result field, through the query results and through /query/contents
    * def r = run({ "marc_ldr_p07": { "$eq": "m" } }, ['marc_ldr_p06'])
    * match records(r) == step13Records
    * match column(r, 'marc_ldr_p06', step13Records) == step13Expected
    Given path 'query', 'contents'
    And request { entityTypeId: '#(entityTypeId)', fields: ['external_id', 'marc_ldr_p06'], ids: '#(contentIds)' }
    When method POST
    Then status 200
    * def contentsRecords = h.recordsOf(response, idField, ids)
    * def contentsColumn = h.columnOf(response, idField, ids, 'marc_ldr_p06', step13Records)
    * match contentsRecords == step13Records
    * match contentsColumn == step13Expected

    # Step 14: position fields are recognized at query time and are not listed on the entity type
    Given path 'entity-types', entityTypeId
    And param includeHidden = true
    When method GET
    Then status 200
    * def positionColumns = karate.filter(karate.jsonPath(response, '$.columns[*].name'), function(name) { return /marc_(ldr|\d{3})_p\d/i.test(name) })
    * match positionColumns == []

    # Step 15: malformed position names are rejected (not narrowed)
    * def malformed = ['marc_ldr_p6', 'marc_ldr_p006', 'marc_ldr_p10_05', 'marc_ldr_p06_06', 'marc_ldr']
    * match notRejected(malformed.map(function(f) { return cond(f, '$eq', 'a') })) == []

    # Step 16: $starts_with and $contains are rejected on a single position
    * match notRejected([cond('marc_ldr_p06', '$starts_with', 'a'), cond('marc_ldr_p06', '$contains', 'a')]) == []

    # Step 17: comparison and regex operators are rejected on a position
    * def unsupported = ['$gt', '$gte', '$lt', '$lte', '$regex']
    * match notRejected(unsupported.map(function(op) { return cond('marc_ldr_p06', op, 'a') })) == []

    # Step 18: data fields have no byte positions
    * match notRejected([cond('marc_245_p06', '$eq', 'a')]) == []

    # Step 19: control fields that are not byte-position fields have no byte positions either
    * match notRejected([cond('marc_001_p00', '$eq', 'a')]) == []

    # Step 20: # or a space in a 006 position list is rejected, each value in the list is checked; \ is accepted
    * match blankRejected(cond('marc_006_p00', '$in', ['a', '#']), false) == true
    * match blankRejected(cond('marc_006_p00', '$nin', ['a', ' ']), false) == true
    * def r = run(cond('marc_006_p00', '$in', ['a', '\\']))
    * match r.status == 'SUCCESS'
    * match records(r) == ['R1', 'R2']

    # Step 21: # or a space in a whole 006 value is rejected; \ is accepted
    * match blankRejected(cond('marc_006', '$eq', 'aabcdj#b####001#1d'), false) == true
    * match blankRejected(cond('marc_006', '$contains', 'j b'), false) == true
    * def r = run(cond('marc_006', '$contains', 'j\\b'))
    * match r.status == 'SUCCESS'
    * match records(r) == ['R1', 'R2']

    # Step 22: 008 single position, 008 range and 007 range, each added as a result column
    * def r = run({ "marc_008_p06": { "$eq": "s" } })
    * match records(r) == ['R1', 'R3', 'R4', 'R5', 'R7']
    * match column(r, 'marc_008_p06', ['R1', 'R3', 'R4', 'R5', 'R7']) == { R1: ['s'], R3: ['s'], R4: ['s'], R5: ['s'], R7: ['s'] }
    * def r = run({ "marc_008_p35_37": { "$eq": "eng" } })
    * match records(r) == ['R1', 'R4']
    * match column(r, 'marc_008_p35_37', ['R1', 'R4']) == { R1: ['eng'], R4: ['eng'] }
    * def r = run({ "marc_007_p00_01": { "$eq": "cr" } })
    * match records(r) == ['R7']
    * match column(r, 'marc_007_p00_01', ['R7']) == { R7: ['cr'] }

    # Step 23: values no seeded record has
    * def r = run({ "marc_008_p06": { "$eq": "z" } })
    * match r.status == 'SUCCESS'
    * match records(r) == []
    * def r = run({ "marc_008_p35_37": { "$eq": "ger" } })
    * match r.status == 'SUCCESS'
    * match records(r) == []

    # Step 24: control-field blanks are queried and shown as \, not # or spaces
    * def r = run({ "marc_008_p35": { "$eq": "\\" } })
    * match records(r) == ['R3']
    * match column(r, 'marc_008_p35', ['R3']) == { R3: ['\\'] }
    * def r = run({ "marc_008_p18_21": { "$eq": "ab\\d" } })
    * match records(r) == ['R3']
    * match column(r, 'marc_008_p18_21', ['R3']) == { R3: ['ab\\d'] }

    # Step 25: a position past the 008's specified length is accepted and finds the overlong 008
    * def r = run({ "marc_008_p45": { "$eq": "z" } })
    * match r.status == 'SUCCESS'
    * match records(r) == ['R4']

    # Step 26: a range only partly inside the 008 counts as empty (R4 is the only 008 with positions 38-41)
    * def r = run({ "marc_008_p38_41": { "$empty": true } }, ['marc_008_p38_41'])
    * match records(r) == ['R1', 'R2', 'R3', 'R5', 'R6', 'R7']
    * match column(r, 'marc_008_p38_41', ['R1', 'R2', 'R3', 'R5', 'R6', 'R7']) == { R1: [], R2: [], R3: [], R5: [], R6: [], R7: [] }
    * def r = run({ "marc_008_p38_41": { "$empty": false } }, ['marc_008_p38_41'])
    * match records(r) == ['R4']
    * match column(r, 'marc_008_p38_41', ['R4']) == { R4: ['\\dk\\'] }
    * def r = run({ "marc_008_p38_41": { "$starts_with": "\\d" } }, ['marc_008_p38_41'])
    * match records(r) == ['R4']

    # Step 27: repeated 006 - each occurrence returns its own value, so a byte shared by both fields is returned twice
    * def r = run({ "marc_006_p00": { "$eq": "a" } })
    * match records(r) == ['R1', 'R2']
    * match column(r, 'marc_006_p00', ['R2']) == { R2: ['a', 'a'] }
    * def r = run({ "marc_006_p01": { "$eq": "x" } })
    * match records(r) == ['R2']
    * match column(r, 'marc_006_p01', ['R2']) == { R2: ['x', 'y'] }

    # Step 28: two 006 positions combined with $and
    * def r = run({ "$and": [{ "marc_006_p01": { "$eq": "x" } }, { "marc_006_p02": { "$eq": "q" } }] })
    * match records(r) == ['R2']
    * match column(r, 'marc_006_p01', ['R2']) == { R2: ['x', 'y'] }
    * match column(r, 'marc_006_p02', ['R2']) == { R2: ['p', 'q'] }

    # Step 29a: 007 with $in and $empty
    * def r = run({ "marc_007_p00": { "$in": ["t", "c"] } })
    * match records(r) == ['R1', 'R2', 'R7']
    * def r = run({ "marc_007_p00": { "$empty": true } })
    * match records(r) == ['R4', 'R5', 'R6']
    * def r = run({ "marc_007_p00": { "$empty": false } })
    * match records(r) == ['R1', 'R2', 'R3', 'R7']

    # Step 29b: a short 008 has no value at a position past its end, so it gives [] like a missing 008
    * def r = run({ "marc_ldr_p06": { "$eq": "a" } }, ['marc_008_p35_37'])
    * match records(r) == ['R1', 'R2', 'R3', 'R4', 'R5', 'R6']
    * match column(r, 'marc_008_p35_37', ['R1', 'R2', 'R3', 'R4', 'R5', 'R6']) == { R1: ['eng'], R2: ['fre'], R3: ['\\\\\\'], R4: ['eng'], R5: [], R6: [] }

    # Step 30a-b: $starts_with and $contains on a control-field range
    * def r = run({ "marc_008_p07_10": { "$starts_with": "202" } })
    * match records(r) == ['R1', 'R2', 'R3', 'R4', 'R7']
    * def r = run({ "marc_008_p07_10": { "$contains": "23" } })
    * match records(r) == ['R2']

    # Step 30c: a single control-field position accepts only $eq, $ne, $in, $nin and $empty
    * match notRejected([cond('marc_008_p06', '$contains', 's'), cond('marc_008_p06', '$starts_with', 's')]) == []

    # Step 31a: malformed control-field position names are rejected
    * match notRejected([cond('marc_008_p6', '$eq', 's'), cond('marc_007_p10_05', '$eq', 's')]) == []

    # Step 31b: whole-tag operators are unchanged
    * def r = run({ "marc_008": { "$contains": "eng" } })
    * match r.status == 'SUCCESS'
    * match records(r) == ['R1', 'R4']

    # Step 31c: a whole-tag value with blanks (four after s2022) is written with \ and shown with \
    * def r3Whole = '240117s2022    nyuab dj b    001 1d    d'.replace(/ /g, '\\')
    * def r = run({ "marc_008": { "$contains": "s2022\\\\\\\\nyu" } }, ['marc_008'])
    * match r.status == 'SUCCESS'
    * match records(r) == ['R3']
    * def r3Cell = column(r, 'marc_008', ['R3']).R3
    * def r3Value = karate.typeOf(r3Cell) == 'list' ? r3Cell[0] : r3Cell
    * match r3Value == r3Whole

    * configure continueOnStepFailure = false
