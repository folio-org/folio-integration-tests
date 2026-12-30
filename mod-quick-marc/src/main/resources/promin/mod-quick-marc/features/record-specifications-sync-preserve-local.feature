Feature: Restore System and Standard validation rules from LOC with preserving local changes

  Background:
    * url baseUrl
    * callonce login testUser
    * def okapitokenUser = okapitoken
    * def headersUser = { 'Content-Type': 'application/json', 'x-okapi-token': '#(okapitokenUser)', 'x-okapi-tenant': '#(testTenant)', 'Accept': 'application/json'  }
    * def bibSpecificationId = '6eefa4c6-bbf7-4845-ad82-de7fc4abd0e3'

    * def toFieldDto =
    """
    function(field) {
      var dto = { tag: field.tag, label: field.label, repeatable: field.repeatable, required: field.required, deprecated: field.deprecated };
      if (field.url) dto.url = field.url;
      return dto;
    }
    """
    * def toSubfieldDto = function(s) { return { code: s.code, label: s.label, repeatable: s.repeatable, required: s.required, deprecated: s.deprecated } }
    * def toFieldState = function(f) { return { id: f.id, tag: f.tag, label: f.label, url: f.url ? f.url : null, repeatable: f.repeatable, required: f.required, deprecated: f.deprecated, scope: f.scope } }
    * def toSubfieldState = function(s) { return { code: s.code, label: s.label, repeatable: s.repeatable, required: s.required, deprecated: s.deprecated, scope: s.scope } }
    * def toIndicatorState = function(i) { return { id: i.id, order: i.order, label: i.label } }
    * def toCodeState = function(c) { return { id: c.id, code: c.code, label: c.label, deprecated: c.deprecated, scope: c.scope } }

  @C1563888
  Scenario: Restore System and Standard validation rules for MARC bib fields with preserve local changes
    * configure readTimeout = 180000

    Given path 'specification-storage/specifications', bibSpecificationId, 'fields'
    And headers headersUser
    When method GET
    Then status 200
    * def originalFields = response.fields
    * def field008 = originalFields.find(f => f.tag == '008')
    * def field010 = originalFields.find(f => f.tag == '010')
    * def field050 = originalFields.find(f => f.tag == '050')
    * def field100 = originalFields.find(f => f.tag == '100')
    * def field245 = originalFields.find(f => f.tag == '245')

    Given path 'specification-storage/fields', field100.id, 'subfields'
    And headers headersUser
    When method GET
    Then status 200
    * def subfield100a = response.subfields.find(s => s.code == 'a')

    Given path 'specification-storage/fields', field050.id, 'indicators'
    And headers headersUser
    When method GET
    Then status 200
    * def indicator050 = response.indicators.find(i => i.order == 1)

    # revert all the changes afterwards, the specification is shared with other features of the tenant
    * def localFieldId = null
    * def fieldsToRestore = karate.map([field008, field010, field100, field245], f => ({ entityPath: 'specification-storage/fields/' + f.id, payload: toFieldDto(f) }))
    * def subfieldsToRestore = [{ entityPath: '#("specification-storage/subfields/" + subfield100a.id)', payload: '#(toSubfieldDto(subfield100a))' }]
    * configure afterScenario =
    """
    function() {
      karate.call('classpath:promin/mod-quick-marc/features/record-specifications-sync-preserve-local.feature@RevertChanges', {
        entitiesToRestore: karate.get('fieldsToRestore').concat(karate.get('subfieldsToRestore')),
        localFieldId: karate.get('localFieldId'),
        field050Id: karate.get('field050').id,
        indicator050Id: karate.get('indicator050').id
      });
    }
    """

    # precondition: local field with indicators, indicator codes and subfields
    Given path 'specification-storage/specifications', bibSpecificationId, 'fields'
    And headers headersUser
    And request { tag: '974', label: 'Custom Field', url: 'http://www.example.org/field974.html', repeatable: true, required: false, deprecated: false }
    When method POST
    Then status 201
    * def localFieldId = response.id

    Given path 'specification-storage/fields', localFieldId, 'indicators'
    And headers headersUser
    And request { order: 1, label: 'Ind 1 of Local field' }
    When method POST
    Then status 201
    * def localInd1Id = response.id

    Given path 'specification-storage/fields', localFieldId, 'indicators'
    And headers headersUser
    And request { order: 2, label: 'Ind 2 of Local field' }
    When method POST
    Then status 201
    * def localInd2Id = response.id

    * def localCodesPath1 = 'specification-storage/indicators/' + localInd1Id + '/indicator-codes'
    * def localCodesPath2 = 'specification-storage/indicators/' + localInd2Id + '/indicator-codes'
    * def localSubfieldsPath = 'specification-storage/fields/' + localFieldId + '/subfields'
    * table localEntities
      | entityPath         | payload                                                                                                           |
      | localCodesPath1    | { code: '1', label: '1st Code of Ind 1 of local field', deprecated: false }                                       |
      | localCodesPath1    | { code: '3', label: '2nd Code of Ind 1 of local field', deprecated: false }                                       |
      | localCodesPath2    | { code: '#', label: 'Code of Ind 2 of local field', deprecated: false }                                           |
      | localSubfieldsPath | { code: 'a', label: 'Subfield of Local field', repeatable: true, required: true, deprecated: false }              |
      | localSubfieldsPath | { code: 'b', label: 'Subfield b of Local field', repeatable: false, required: false, deprecated: false }          |
      | localSubfieldsPath | { code: '1', label: 'Subfield 1 of Local field', repeatable: false, required: false, deprecated: false }          |
    * call read('record-specifications-sync-preserve-local.feature@CreateEntity') localEntities

    # precondition: user changes of system (245, 008) and standard (100, 100 $a, 010) entities
    * def field245Update = toFieldDto(field245)
    * set field245Update.url = 'https://www.updated.com'
    * def field008Update = toFieldDto(field008)
    * set field008Update.url = 'https://www.updated.com/008'
    * def field100Update = toFieldDto(field100)
    * set field100Update.url = 'https://www.loc.gov/marc/bibliographic/bd100/updated.html'
    * set field100Update.required = true
    * def field010Update = toFieldDto(field010)
    * remove field010Update.url
    * def subfield100aUpdate = toSubfieldDto(subfield100a)
    * set subfield100aUpdate.required = true
    * table changedEntities
      | entityPath                                          | payload            |
      | 'specification-storage/fields/' + field245.id       | field245Update     |
      | 'specification-storage/fields/' + field008.id       | field008Update     |
      | 'specification-storage/fields/' + field100.id       | field100Update     |
      | 'specification-storage/fields/' + field010.id       | field010Update     |
      | 'specification-storage/subfields/' + subfield100a.id | subfield100aUpdate |
    * call read('record-specifications-sync-preserve-local.feature@UpdateEntity') changedEntities

    # precondition: entities appended to standard 050 field
    * def codes050Path = 'specification-storage/indicators/' + indicator050.id + '/indicator-codes'
    * def subfields050Path = 'specification-storage/fields/' + field050.id + '/subfields'
    * table appendedEntities
      | entityPath       | payload                                                                                                                  |
      | codes050Path     | { code: '4', label: 'Appened indicator code of 1st ind of 050 field', deprecated: false }                                |
      | subfields050Path | { code: 'x', label: 'Appended subfield code of 050 field', repeatable: true, required: false, deprecated: false }        |
      | subfields050Path | { code: '9', label: '2nd Appended subfield code of 050 field', repeatable: true, required: false, deprecated: true }     |
    * call read('record-specifications-sync-preserve-local.feature@CreateEntity') appendedEntities

    # collect the state before the sync to compare with
    Given path 'specification-storage/specifications', bibSpecificationId, 'fields'
    And headers headersUser
    When method GET
    Then status 200
    * def changedTags = ['008', '010', '050', '100', '245', '974']
    * def fieldsBefore = karate.map(response.fields.filter(f => changedTags.includes(f.tag)), toFieldState)
    * match fieldsBefore == '#[6]'

    Given path 'specification-storage/fields', localFieldId, 'indicators'
    And headers headersUser
    When method GET
    Then status 200
    * def localIndicatorsBefore = karate.map(response.indicators, toIndicatorState)

    Given path localCodesPath1
    And headers headersUser
    When method GET
    Then status 200
    * def localCodes1Before = karate.map(response.codes, toCodeState)

    Given path localCodesPath2
    And headers headersUser
    When method GET
    Then status 200
    * def localCodes2Before = karate.map(response.codes, toCodeState)

    Given path localSubfieldsPath
    And headers headersUser
    When method GET
    Then status 200
    * def localSubfieldsBefore = karate.map(response.subfields, toSubfieldState)

    # step 1: restore System and Standard validation rules preserving local changes
    Given path 'specification-storage/specifications', bibSpecificationId, 'sync'
    And param preserveLocal = true
    And headers headersUser
    When method POST
    Then status 202

    # step 2: all changes made by user are preserved
    Given path 'specification-storage/specifications', bibSpecificationId, 'fields'
    And headers headersUser
    When method GET
    Then status 200
    * def fieldsAfter = karate.map(response.fields.filter(f => changedTags.includes(f.tag)), toFieldState)
    * match fieldsAfter contains only fieldsBefore
    * def fieldAfter = function(tag) { return fieldsAfter.find(f => f.tag == tag) }
    * match fieldAfter('245').url == field245Update.url
    * match fieldAfter('008').url == field008Update.url
    * match fieldAfter('010').url == null
    * match fieldAfter('100') contains { url: '#(field100Update.url)', required: true, scope: 'standard' }
    * match fieldAfter('974') contains { id: '#(localFieldId)', scope: 'local' }

    Given path 'specification-storage/fields', field100.id, 'subfields'
    And headers headersUser
    When method GET
    Then status 200
    * def subfield100aAfter = response.subfields.find(s => s.code == 'a')
    * match subfield100aAfter contains { required: true, scope: 'standard' }

    Given path codes050Path
    And headers headersUser
    When method GET
    Then status 200
    * def appendedCode = response.codes.find(c => c.code == '4')
    * match appendedCode contains { label: 'Appened indicator code of 1st ind of 050 field', deprecated: false, scope: 'local' }

    Given path subfields050Path
    And headers headersUser
    When method GET
    Then status 200
    * def appendedSubfields = karate.map(response.subfields.filter(s => s.code == 'x' || s.code == '9'), toSubfieldState)
    * match appendedSubfields contains only
    """
    [
      { code: 'x', label: 'Appended subfield code of 050 field', repeatable: true, required: false, deprecated: false, scope: 'local' },
      { code: '9', label: '2nd Appended subfield code of 050 field', repeatable: true, required: false, deprecated: true, scope: 'local' }
    ]
    """

    Given path 'specification-storage/fields', localFieldId, 'indicators'
    And headers headersUser
    When method GET
    Then status 200
    * match karate.map(response.indicators, toIndicatorState) contains only localIndicatorsBefore

    Given path localCodesPath1
    And headers headersUser
    When method GET
    Then status 200
    * match karate.map(response.codes, toCodeState) contains only localCodes1Before

    Given path localCodesPath2
    And headers headersUser
    When method GET
    Then status 200
    * match karate.map(response.codes, toCodeState) contains only localCodes2Before

    Given path localSubfieldsPath
    And headers headersUser
    When method GET
    Then status 200
    * match karate.map(response.subfields, toSubfieldState) contains only localSubfieldsBefore

  @Ignore #Util scenario, accept 'entityPath', 'payload' parameters
  @CreateEntity
  Scenario: Create specification entity
    Given path entityPath
    And headers headersUser
    And request payload
    When method POST
    Then status 201

  @Ignore #Util scenario, accept 'entityPath', 'payload' parameters
  @UpdateEntity
  Scenario: Update specification entity
    Given path entityPath
    And headers headersUser
    And request payload
    When method PUT
    Then status 202

  @Ignore #Util scenario, accept 'entityPath' parameter
  @DeleteEntity
  Scenario: Delete specification entity
    Given path entityPath
    And headers headersUser
    When method DELETE
    Then status 204

  @Ignore #Util scenario, accept 'entitiesToRestore', 'localFieldId', 'field050Id', 'indicator050Id' parameters
  @RevertChanges
  Scenario: Revert user changes of the specification
    * call read('record-specifications-sync-preserve-local.feature@UpdateEntity') entitiesToRestore

    Given path 'specification-storage/fields', field050Id, 'subfields'
    And headers headersUser
    When method GET
    Then status 200
    * def appendedSubfields = response.subfields.filter(s => s.scope == 'local' && (s.code == 'x' || s.code == '9'))

    Given path 'specification-storage/indicators', indicator050Id, 'indicator-codes'
    And headers headersUser
    When method GET
    Then status 200
    * def appendedCodes = response.codes.filter(c => c.scope == 'local' && c.code == '4')

    * def entitiesToDelete = karate.map(appendedSubfields, s => ({ entityPath: 'specification-storage/subfields/' + s.id }))
    * def codesToDelete = karate.map(appendedCodes, c => ({ entityPath: 'specification-storage/indicator-codes/' + c.id }))
    * def localFieldToDelete = localFieldId ? [{ entityPath: 'specification-storage/fields/' + localFieldId }] : []
    * def entitiesToDelete = karate.append(entitiesToDelete, codesToDelete, localFieldToDelete)
    * call read('record-specifications-sync-preserve-local.feature@DeleteEntity') entitiesToDelete
