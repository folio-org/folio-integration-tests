Feature: Query dynamic MARC fields

  # Exercises the dynamic MARC field grammar against the composite_instance_srs_bib entity type.
  # MARC fields are not declared columns; they are referenced by name and recognized at query time.

  Background:
    * url baseUrl
    * callonce login testUser
    * configure headers = { 'Content-Type': 'application/json', 'x-okapi-token': '#(okapitoken)', 'x-okapi-tenant': '#(testTenant)', 'Accept': '*/*' }
    * configure retry = { count: 30, interval: 2000 }
    * def marcBibEntityTypeId = 'bce8ea43-1271-54ca-99ad-aa185e8b5b1b'
    * def marcInstanceId = 'aa000000-0000-4000-8000-0000000000a1'
    * def marcTitle = 'Integration MARC title'
    * def marcStatement = 'an integration statement'

    # Byte-position fields: the seeded record carries
    #   leader '00000nam a2200000 c 4500'
    #   008    '260101s2026    nyua   j      000 1 eng d' (40 bytes; 06 = 's', 35-37 = 'eng', 38 = blank)
    #   006    'aa   j      000 1d' and 'ab   j      001 0d' (same 00 = 'a', different 01 = 'a'/'b')
    # Leader byte-position values like 'a' are common, so these queries are scoped to the seeded instance to stay
    # independent of any other MARC records in the tenant.
    * def scopedToMarcInstance = function(condition) { return '{"$and":[{"instance.id":{"$eq":"' + marcInstanceId + '"}},' + condition + ']}' }

  Scenario: Tag-only MARC field returns every subfield value for the tag
    * def fqlQuery = '{"marc_bib.marc_245":{"$eq":"' + marcTitle + '"}}'
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(fqlQuery)', fields: ['instance.id', 'marc_bib.marc_245'] }
    And retry until response.totalRecords == 1
    When method GET
    Then status 200
    And match response.content[0]['instance.id'] == marcInstanceId
    And match response.content[0]['marc_bib.marc_245'] contains marcTitle
    And match response.content[0]['marc_bib.marc_245'] contains marcStatement

  Scenario: Subfield MARC field returns only the targeted subfield
    * def fqlQuery = '{"marc_bib.marc_245_a":{"$eq":"' + marcTitle + '"}}'
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(fqlQuery)', fields: ['instance.id', 'marc_bib.marc_245_a'] }
    And retry until response.totalRecords == 1
    When method GET
    Then status 200
    And match response.content[0]['instance.id'] == marcInstanceId
    And match response.content[0]['marc_bib.marc_245_a'] contains marcTitle
    And match response.content[0]['marc_bib.marc_245_a'] !contains marcStatement

  Scenario: Indicator-target MARC field returns the indicator value
    * def fqlQuery = '{"marc_bib.marc_245_ind1":{"$eq":"1"}}'
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(fqlQuery)', fields: ['instance.id', 'marc_bib.marc_245_ind1'] }
    And retry until response.totalRecords == 1
    When method GET
    Then status 200
    And match response.content[0]['instance.id'] == marcInstanceId
    And match response.content[0]['marc_bib.marc_245_ind1'] contains '1'

  Scenario: Constrained-subfield MARC field (one indicator) returns the subfield when the indicator matches
    * def fqlQuery = '{"marc_bib.marc_245_ind1_1_a":{"$eq":"' + marcTitle + '"}}'
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(fqlQuery)', fields: ['instance.id', 'marc_bib.marc_245_ind1_1_a'] }
    And retry until response.totalRecords == 1
    When method GET
    Then status 200
    And match response.content[0]['instance.id'] == marcInstanceId
    And match response.content[0]['marc_bib.marc_245_ind1_1_a'] contains marcTitle

  Scenario: Dual-indicator subfield MARC field returns the subfield when both indicators match
    * def fqlQuery = '{"marc_bib.marc_245_ind1_1_ind2_0_a":{"$eq":"' + marcTitle + '"}}'
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(fqlQuery)', fields: ['instance.id', 'marc_bib.marc_245_ind1_1_ind2_0_a'] }
    And retry until response.totalRecords == 1
    When method GET
    Then status 200
    And match response.content[0]['instance.id'] == marcInstanceId
    And match response.content[0]['marc_bib.marc_245_ind1_1_ind2_0_a'] contains marcTitle

  Scenario: Constrained indicator-target MARC field returns the target indicator when the other matches
    * def fqlQuery = '{"marc_bib.marc_245_ind2_0_ind1":{"$eq":"1"}}'
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(fqlQuery)', fields: ['instance.id', 'marc_bib.marc_245_ind2_0_ind1'] }
    And retry until response.totalRecords == 1
    When method GET
    Then status 200
    And match response.content[0]['instance.id'] == marcInstanceId
    And match response.content[0]['marc_bib.marc_245_ind2_0_ind1'] contains '1'

  Scenario: Tag-only MARC field on a control field returns the control-field value
    * def fqlQuery = '{"marc_bib.marc_001":{"$eq":"marcbibinttest01"}}'
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(fqlQuery)', fields: ['instance.id', 'marc_bib.marc_001'] }
    And retry until response.totalRecords == 1
    When method GET
    Then status 200
    And match response.content[0]['instance.id'] == marcInstanceId
    And match response.content[0]['marc_bib.marc_001'] contains 'marcbibinttest01'

  Scenario: Indicator constraints actually filter (no match when a constrained indicator differs)
    # First confirm the record is indexed via a query known to match, so the negative checks below are not
    # false passes caused by indexing lag.
    * def presentQuery = '{"marc_bib.marc_245_a":{"$eq":"' + marcTitle + '"}}'
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(presentQuery)', fields: ['instance.id'] }
    And retry until response.totalRecords == 1
    When method GET
    Then status 200

    # One indicator constrained: seeded 245 has ind1=1, so constraining ind1=3 must exclude it.
    * def missOneIndicator = '{"marc_bib.marc_245_ind1_3_a":{"$eq":"' + marcTitle + '"}}'
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(missOneIndicator)', fields: ['instance.id'] }
    When method GET
    Then status 200
    And match response.totalRecords == 0

    # Dual-indicator: seeded 245 is ind1=1/ind2=0. A wrong ind2 must exclude it even though ind1 matches -
    # guards against ind2 being dropped from the SQL, which the positive scenario (matching on ind1) can't catch.
    * def missDualIndicator = '{"marc_bib.marc_245_ind1_1_ind2_9_a":{"$eq":"' + marcTitle + '"}}'
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(missDualIndicator)', fields: ['instance.id'] }
    When method GET
    Then status 200
    And match response.totalRecords == 0

    # Constrained indicator-target: constrain ind2=9 (seeded is ind2=0) while targeting ind1 - must exclude,
    # proving the constraint is applied to the indicator-target query shape too.
    * def missIndicatorTarget = '{"marc_bib.marc_245_ind2_9_ind1":{"$eq":"1"}}'
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(missIndicatorTarget)', fields: ['instance.id'] }
    When method GET
    Then status 200
    And match response.totalRecords == 0

  Scenario: Value and tag predicates exclude non-matching records
    * def presentQuery = '{"marc_bib.marc_245_a":{"$eq":"' + marcTitle + '"}}'
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(presentQuery)', fields: ['instance.id'] }
    And retry until response.totalRecords == 1
    When method GET
    Then status 200

    # Wrong value: the value predicate must exclude a value the 245 $a does not hold.
    * def missValue = '{"marc_bib.marc_245_a":{"$eq":"No such MARC value"}}'
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(missValue)', fields: ['instance.id'] }
    When method GET
    Then status 200
    And match response.totalRecords == 0

    # Tag scoping: "Integration MARC variant" is the 246 $a, not the 245 $a - a 245 query must not match 246
    # content, proving field_no is enforced.
    * def missTag = '{"marc_bib.marc_245_a":{"$eq":"Integration MARC variant"}}'
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(missTag)', fields: ['instance.id'] }
    When method GET
    Then status 200
    And match response.totalRecords == 0

  # ---- Control-field byte positions ----------------------------------------------------------------------------

  Scenario: Control-field single position matches the byte at that position
    * def fqlQuery = scopedToMarcInstance('{"marc_bib.marc_008_p06":{"$eq":"s"}}')
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(fqlQuery)', fields: ['instance.id', 'marc_bib.marc_008_p06'] }
    And retry until response.totalRecords == 1
    When method GET
    Then status 200
    And match response.content[0]['instance.id'] == marcInstanceId
    And match response.content[0]['marc_bib.marc_008_p06'] == ['s']

  Scenario: Control-field position range matches the bytes in that range
    * def fqlQuery = scopedToMarcInstance('{"marc_bib.marc_008_p35_37":{"$eq":"eng"}}')
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(fqlQuery)', fields: ['instance.id', 'marc_bib.marc_008_p35_37'] }
    And retry until response.totalRecords == 1
    When method GET
    Then status 200
    And match response.content[0]['instance.id'] == marcInstanceId
    And match response.content[0]['marc_bib.marc_008_p35_37'] == ['eng']

  Scenario: Control-field positions exclude non-matching values and match blanks as #
    # Confirm the record is indexed first, so the negative check below is not a false pass caused by indexing lag.
    * def presentQuery = scopedToMarcInstance('{"marc_bib.marc_008_p06":{"$eq":"s"}}')
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(presentQuery)', fields: ['instance.id'] }
    And retry until response.totalRecords == 1
    When method GET
    Then status 200

    # Wrong value: 008/35-37 is 'eng', so 'fre' must not match.
    * def missValue = scopedToMarcInstance('{"marc_bib.marc_008_p35_37":{"$eq":"fre"}}')
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(missValue)', fields: ['instance.id'] }
    When method GET
    Then status 200
    And match response.totalRecords == 0

    # Blank single position: 008/38 is a space in the record and is queried as '#'.
    * def blankPosition = scopedToMarcInstance('{"marc_bib.marc_008_p38":{"$eq":"#"}}')
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(blankPosition)', fields: ['instance.id'] }
    When method GET
    Then status 200
    And match response.totalRecords == 1
    And match response.content[0]['instance.id'] == marcInstanceId

    # Blank range: 008/11-14 (Date 2) is four spaces, queried as one '#' per position.
    * def blankRange = scopedToMarcInstance('{"marc_bib.marc_008_p11_14":{"$eq":"####"}}')
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(blankRange)', fields: ['instance.id'] }
    When method GET
    Then status 200
    And match response.totalRecords == 1
    And match response.content[0]['instance.id'] == marcInstanceId

  Scenario: Control-field position past the tag's specified length is accepted but holds no value
    # An 008 is 40 bytes (00-39). The grammar has no per-tag maximum, so marc_008_p40 is a valid field (it exists to
    # find malformed overlong 008s), but on a well-formed 008 it has no value.
    * def presentQuery = scopedToMarcInstance('{"marc_bib.marc_008_p06":{"$eq":"s"}}')
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(presentQuery)', fields: ['instance.id'] }
    And retry until response.totalRecords == 1
    When method GET
    Then status 200

    * def hasValueQuery = scopedToMarcInstance('{"marc_bib.marc_008_p40":{"$empty":false}}')
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(hasValueQuery)', fields: ['instance.id'] }
    When method GET
    Then status 200
    And match response.totalRecords == 0

    * def emptyQuery = scopedToMarcInstance('{"marc_bib.marc_008_p40":{"$empty":true}}')
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(emptyQuery)', fields: ['instance.id', 'marc_bib.marc_008_p40'] }
    When method GET
    Then status 200
    And match response.totalRecords == 1
    And match response.content[0]['instance.id'] == marcInstanceId
    # No value: null, absent, or an empty array, depending on how empty MARC values are serialized.
    And match response.content[0] contains { 'marc_bib.marc_008_p40': '##[0]' }

  Scenario: Control-field positions can be retrieved as result columns
    * def fqlQuery = '{"instance.id":{"$eq":"' + marcInstanceId + '"}}'
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(fqlQuery)', fields: ['instance.id', 'marc_bib.marc_008_p06', 'marc_bib.marc_008_p07_10', 'marc_bib.marc_008_p35_37'] }
    And retry until response.totalRecords == 1
    When method GET
    Then status 200
    And match response.content[0]['instance.id'] == marcInstanceId
    And match response.content[0]['marc_bib.marc_008_p06'] == ['s']
    And match response.content[0]['marc_bib.marc_008_p07_10'] == ['2026']
    And match response.content[0]['marc_bib.marc_008_p35_37'] == ['eng']

  Scenario: Repeated control field suppresses duplicate bytes at a position
    # The two seeded 006s differ as whole fields (so SRS indexes both rows), but share 006/00 = 'a'. Retrieving
    # 006/00 must return 'a' once, not once per 006; 006/01 differs ('a' vs 'b'), proving both 006s are indexed.
    * def fqlQuery = scopedToMarcInstance('{"marc_bib.marc_006_p00":{"$eq":"a"}}')
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(fqlQuery)', fields: ['instance.id', 'marc_bib.marc_006_p00', 'marc_bib.marc_006_p01'] }
    And retry until response.totalRecords == 1
    When method GET
    Then status 200
    And match response.content[0]['instance.id'] == marcInstanceId
    And match response.content[0]['marc_bib.marc_006_p00'] == ['a']
    And match response.content[0]['marc_bib.marc_006_p01'] contains only ['a', 'b']

  # ---- Leader byte positions -----------------------------------------------------------------------------------

  Scenario: Leader position aligning with a stored column matches and is retrievable
    # marc_indexers_leader stores 06 in its own column (p_06).
    * def fqlQuery = scopedToMarcInstance('{"marc_bib.marc_ldr_p06":{"$eq":"a"}}')
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(fqlQuery)', fields: ['instance.id', 'marc_bib.marc_ldr_p06'] }
    And retry until response.totalRecords == 1
    When method GET
    Then status 200
    And match response.content[0]['instance.id'] == marcInstanceId
    And match response.content[0]['marc_bib.marc_ldr_p06'] == ['a']

    * def missValue = scopedToMarcInstance('{"marc_bib.marc_ldr_p06":{"$eq":"c"}}')
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(missValue)', fields: ['instance.id'] }
    When method GET
    Then status 200
    And match response.totalRecords == 0

  Scenario: Leader position range spanning stored column boundaries matches and is retrievable
    # 05-07 crosses the p_05, p_06 and p_07 columns; 17-19 also crosses columns and includes stored blanks ('#').
    * def fqlQuery = scopedToMarcInstance('{"marc_bib.marc_ldr_p05_07":{"$eq":"nam"}}')
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(fqlQuery)', fields: ['instance.id', 'marc_bib.marc_ldr_p05_07', 'marc_bib.marc_ldr_p17_19'] }
    And retry until response.totalRecords == 1
    When method GET
    Then status 200
    And match response.content[0]['instance.id'] == marcInstanceId
    And match response.content[0]['marc_bib.marc_ldr_p05_07'] == ['nam']
    And match response.content[0]['marc_bib.marc_ldr_p17_19'] == ['#c#']

  Scenario: Leader position 23 is not stored and returns empty
    # The seeded leader's byte 23 is '0', but marc_indexers_leader does not store position 23, so it has no value.
    * def presentQuery = scopedToMarcInstance('{"marc_bib.marc_ldr_p06":{"$eq":"a"}}')
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(presentQuery)', fields: ['instance.id'] }
    And retry until response.totalRecords == 1
    When method GET
    Then status 200

    * def valueQuery = scopedToMarcInstance('{"marc_bib.marc_ldr_p23":{"$eq":"0"}}')
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(valueQuery)', fields: ['instance.id'] }
    When method GET
    Then status 200
    And match response.totalRecords == 0

    * def emptyQuery = scopedToMarcInstance('{"marc_bib.marc_ldr_p23":{"$empty":true}}')
    Given path 'query'
    And params { entityTypeId: '#(marcBibEntityTypeId)', query: '#(emptyQuery)', fields: ['instance.id', 'marc_bib.marc_ldr_p23'] }
    When method GET
    Then status 200
    And match response.totalRecords == 1
    And match response.content[0]['instance.id'] == marcInstanceId
    # No value: null, absent, or an empty array, depending on how empty MARC values are serialized.
    And match response.content[0] contains { 'marc_bib.marc_ldr_p23': '##[0]' }
