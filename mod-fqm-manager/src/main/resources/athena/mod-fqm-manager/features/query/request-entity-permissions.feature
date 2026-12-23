# For FAT-29304 (UXPROD-5164: MODFQMMGR-1091, MODFQMMGR-1180, MODFQMMGR-1181)
Feature: Request Record Types And The Open Request Count Require The Request Permission

  Background:
    * print karate.info.scenarioName
    * url baseUrl
    * callonce login testUser
    * def testUserHeaders = { 'Content-Type': 'application/json', 'x-okapi-token': '#(okapitoken)', 'x-okapi-tenant': '#(testTenant)', 'Accept': '*/*' }
    * configure headers = testUserHeaders
    * def requestEntityTypeId = 'a969695a-6d91-5639-ba63-b6597b2954ed'
    * def itemReconciliationEntityTypeId = 'b542ecf0-49ed-4ef9-8515-29b99a3b84de'
    * def collectionAnalysisEntityTypeId = '69096b80-0d66-4c5d-a47e-5ca70c0dacac'
    * def usersWithOpenTransactionsEntityTypeId = '407e9d51-7f8b-4041-8869-b9eb238f1823'
    * def requestPermission = 'circulation-storage.requests.collection.get'
    * def cancellationReasonPermission = 'circulation-storage.cancellation-reasons.collection.get'
    * def createRequest = read('classpath:athena/mod-fqm-manager/features/util/create-request.feature')
    * def createPatron = read('classpath:athena/mod-fqm-manager/features/util/create-patron.feature')
    * def runSyncQuery = read('classpath:athena/mod-fqm-manager/features/util/run-sync-query.feature')
    * def permissionUsers = callonce read('classpath:athena/mod-fqm-manager/features/util/create-request-permission-users.feature')

    # FQL builders
    * def cond = function(field, operator, value) { return '{"' + field + '":{"' + operator + '":' + JSON.stringify(value) + '}}' }
    * def fql = function(conditions) { return '{"$and":[' + conditions.join(',') + ']}' }
    # Result helpers
    * def firstWhere = function(rows, field, value) { return karate.filter(rows, function(row) { return row[field] == value })[0] }
    * def headersFor = function(token) { return { 'Content-Type': 'application/json', 'x-okapi-token': token, 'x-okapi-tenant': testTenant, 'Accept': '*/*' } }

  @Negative
  Scenario: Request Record Types Are Not Available Without The Request Or Cancellation Reason Permission
    # Embedded expressions: Karate reads a bare name inside [ ] as a string, not as the variable
    * def requestRecordTypes = ['#(requestEntityTypeId)', '#(itemReconciliationEntityTypeId)', '#(collectionAnalysisEntityTypeId)']
    * def requestFilter = fql([cond('status', '$eq', 'Open - Not yet filled')])

    # 1. Open The List Of Record Types As A User Without The Request Permission
    * def withoutRequestLogin = call login permissionUsers.userWithoutRequestPermission
    * configure headers = headersFor(withoutRequestLogin.okapitoken)
    Given path 'entity-types'
    When method GET
    Then status 200
    * def offeredRequestTypes = karate.filter(response.entityTypes, function(entityType) { return requestRecordTypes.indexOf(entityType.id) >= 0 })
    And match offeredRequestTypes == []

    # 2. Check That Only The Request Permission Is Missing For The Three Record Types
    Given path 'entity-types'
    And param includeInaccessible = true
    When method GET
    Then status 200
    * def requestSummary = firstWhere(response.entityTypes, 'id', requestEntityTypeId)
    * def reconciliationSummary = firstWhere(response.entityTypes, 'id', itemReconciliationEntityTypeId)
    * def analysisSummary = firstWhere(response.entityTypes, 'id', collectionAnalysisEntityTypeId)
    And match requestSummary.missingPermissions == ['#(requestPermission)']
    And match reconciliationSummary.missingPermissions == ['#(requestPermission)']
    And match analysisSummary.missingPermissions == ['#(requestPermission)']

    # 3. Open And Query The Request Record Type As A User Without The Request Permission
    Given path 'entity-types', requestEntityTypeId
    When method GET
    Then status 401
    And match $.message contains requestPermission

    Given path 'query'
    And params { entityTypeId: '#(requestEntityTypeId)', query: '#(requestFilter)', fields: ['id'] }
    When method GET
    Then status 401
    And match $.message contains requestPermission

    # 4. Open The List Of Record Types As A User Without The Cancellation Reason Permission
    * def withoutCancellationReasonLogin = call login permissionUsers.userWithoutCancellationReasonPermission
    * configure headers = headersFor(withoutCancellationReasonLogin.okapitoken)
    Given path 'entity-types'
    And param includeInaccessible = true
    When method GET
    Then status 200
    * def requestSummary = firstWhere(response.entityTypes, 'id', requestEntityTypeId)
    * def reconciliationSummary = firstWhere(response.entityTypes, 'id', itemReconciliationEntityTypeId)
    * def analysisSummary = firstWhere(response.entityTypes, 'id', collectionAnalysisEntityTypeId)
    # The composites need every permission of the record types they join, the cancellation reason one included
    # An accessible record type has no missing permissions (the key may be left out)
    And match requestSummary contains { missingPermissions: '##[0]' }
    And match reconciliationSummary.missingPermissions == ['#(cancellationReasonPermission)']
    And match analysisSummary.missingPermissions == ['#(cancellationReasonPermission)']

    # 5. Query The Request Record Type And A Composite As A User Without The Cancellation Reason Permission
    Given path 'query'
    And params { entityTypeId: '#(requestEntityTypeId)', query: '#(requestFilter)', fields: ['id'] }
    When method GET
    Then status 200

    * def compositeFilter = fql([cond('requests.status', '$eq', 'Open - Not yet filled')])
    Given path 'query'
    And params { entityTypeId: '#(itemReconciliationEntityTypeId)', query: '#(compositeFilter)', fields: ['requests.id'] }
    When method GET
    Then status 401
    And match $.message contains cancellationReasonPermission

  @Positive
  Scenario: Users With Open Transactions Counts Open Requests Only For Users With The Request Permission
    * def suffix = random_string()
    * def patronGroupId = call uuid
    * def patronId = call uuid
    * def instanceId = call uuid

    # Prerequisites: a patron with two open requests and one filled request
    Given path 'groups'
    And request { id: '#(patronGroupId)', group: '#("Open transactions patrons " + suffix)', desc: 'Patron group of the open request count case' }
    When method POST
    Then status 201
    * def v = call createPatron { userId: '#(patronId)', barcode: '#("RQOPEN" + suffix)', firstName: 'Open', lastName: '#("Requests " + suffix)', patronGroupId: '#(patronGroupId)' }
    * def requestRows =
      """
      [
        { requestRecord: { id: '#(uuid())', requestLevel: 'Title', requestType: 'Hold', status: 'Open - Not yet filled', requestDate: '2026-02-10T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', instanceId: '#(instanceId)', requesterId: '#(patronId)' } },
        { requestRecord: { id: '#(uuid())', requestLevel: 'Title', requestType: 'Hold', status: 'Open - Awaiting pickup', requestDate: '2026-02-11T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', instanceId: '#(instanceId)', requesterId: '#(patronId)' } },
        { requestRecord: { id: '#(uuid())', requestLevel: 'Title', requestType: 'Hold', status: 'Closed - Filled', requestDate: '2026-02-12T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', instanceId: '#(instanceId)', requesterId: '#(patronId)' } }
      ]
      """
    * def v = call createRequest requestRows

    # 1. Check The Open Request Count As A User With The Request Permission
    * def patronFilter = fql([cond('user.id', '$eq', patronId)])
    * def countFields = ['user.id', 'transaction_summary.open_requests_count', 'transaction_summary.has_open_transactions']
    * def result = call runSyncQuery { entityTypeId: '#(usersWithOpenTransactionsEntityTypeId)', fqlQuery: '#(patronFilter)', fields: '#(countFields)' }
    * match result.totalRecords == 1
    # Only open requests are counted: 2 open, the filled one is not
    * match result.content[0] contains { 'transaction_summary.open_requests_count': 2, 'transaction_summary.has_open_transactions': true }

    # 2. Open Users With Open Transactions As A User Without The Request Permission
    * def withoutRequestLogin = call login permissionUsers.userWithoutRequestPermission
    * configure headers = headersFor(withoutRequestLogin.okapitoken)
    Given path 'entity-types', usersWithOpenTransactionsEntityTypeId
    When method GET
    Then status 401
    And match $.message contains requestPermission

    # 3. Query Users With Open Transactions As A User Without The Request Permission
    Given path 'query'
    And params { entityTypeId: '#(usersWithOpenTransactionsEntityTypeId)', query: '#(patronFilter)', fields: '#(countFields)' }
    When method GET
    Then status 401
    And match $.message contains requestPermission
