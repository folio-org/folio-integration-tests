# For FAT-29304 (UXPROD-5164: MODFQMMGR-1181)
Feature: Requests With Related Records Combines A Request With Its Current Patron, Instance, Holdings And Item

  Background:
    * print karate.info.scenarioName
    * url baseUrl
    * callonce login testUser
    * configure headers = { 'Content-Type': 'application/json', 'x-okapi-token': '#(okapitoken)', 'x-okapi-tenant': '#(testTenant)', 'Accept': '*/*' }
    * def collectionAnalysisEntityTypeId = '69096b80-0d66-4c5d-a47e-5ca70c0dacac'
    * def createInstance = read('classpath:athena/mod-fqm-manager/features/util/create-instance.feature')
    * def createHoldings = read('classpath:athena/mod-fqm-manager/features/util/create-holdings.feature')
    * def createItem = read('classpath:athena/mod-fqm-manager/features/util/create-item.feature')
    * def createPatron = read('classpath:athena/mod-fqm-manager/features/util/create-patron.feature')
    * def createRequest = read('classpath:athena/mod-fqm-manager/features/util/create-request.feature')
    * def runSyncQuery = read('classpath:athena/mod-fqm-manager/features/util/run-sync-query.feature')
    * def referenceSuffix = random_string()
    * def refData = callonce read('classpath:athena/mod-fqm-manager/features/util/create-request-reference-data.feature') { suffix: '#(referenceSuffix)' }

    # FQL builders
    * def cond = function(field, operator, value) { return '{"' + field + '":{"' + operator + '":' + JSON.stringify(value) + '}}' }
    * def fql = function(conditions) { return '{"$and":[' + conditions.join(',') + ']}' }
    # Result helpers: empty fields are left out, so an expected row lists only the fields that have a value
    * def firstWhere = function(rows, field, value) { return karate.filter(rows, function(row) { return row[field] == value })[0] }
    * def compact = function(object) { var result = {}; for (var key in object) { if (object[key] != null && object[key] !== '') result[key] = object[key] } return result }
    * def sortedNames = function(names) { return karate.sort(names, function(name) { return name }) }

  @Positive
  Scenario: Collection Analysis Returns The Current Requester, Patron Group, Instance, Holdings And Item For A Request
    * def suffix = random_string()
    * def patronId = call uuid
    * def instanceId = call uuid
    * def holdingsId = call uuid
    * def itemId = call uuid
    * def requestId = call uuid
    * def patronBarcode = 'RQAN' + suffix
    * def patronLastName = 'Analysis ' + suffix
    * def instanceTitle = 'Collection analysis title ' + suffix
    * def itemBarcode = 'RQANITEM' + suffix
    * def callNumber = 'QA76.9 .A5 ' + suffix

    # Prerequisites: a patron in the request patron group and an item-level recall on a checked-out item of the reserve shelf
    * def v = call createPatron { userId: '#(patronId)', barcode: '#(patronBarcode)', firstName: 'Katherine', lastName: '#(patronLastName)', patronGroupId: '#(refData.patronGroupId)' }
    * def v = call createInstance { instanceId: '#(instanceId)', title: '#(instanceTitle)', instanceTypeId: '#(refData.instanceTypeId)' }
    * def v = call createHoldings { holdingsId: '#(holdingsId)', instanceId: '#(instanceId)', locationId: '#(refData.holdingsLocationId)', sourceId: '#(refData.holdingsSourceId)' }
    * def v = call createItem { itemId: '#(itemId)', holdingsId: '#(holdingsId)', barcode: '#(itemBarcode)', status: 'Checked out', callNumber: '#(callNumber)', materialTypeId: '#(refData.materialTypeId)', loanTypeId: '#(refData.loanTypeId)', locationId: '#(refData.itemLocationId)' }
    * def requestRecord =
      """
      {
        id: '#(requestId)', requestLevel: 'Item', requestType: 'Recall', status: 'Open - Not yet filled',
        requestDate: '2026-02-10T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', position: 1,
        instanceId: '#(instanceId)', holdingsRecordId: '#(holdingsId)', itemId: '#(itemId)', requesterId: '#(patronId)',
        pickupServicePointId: '#(refData.pickupServicePointId)',
        requester: { firstName: 'Katherine', lastName: '#(patronLastName)', barcode: '#(patronBarcode)' },
        instance: { title: '#(instanceTitle)' },
        item: { barcode: '#(itemBarcode)', retrievalServicePointId: '#(refData.retrievalServicePointId)' }
      }
      """
    * def v = call createRequest { requestRecord: '#(requestRecord)' }

    # 1. Query The Request With Its Related Records
    * def fields = ['requests.id', 'requests.request_type', 'requests.status', 'users.barcode', 'users.last_name', 'groups.group', 'instance.title', 'holdings_effective_location.name', 'items.barcode', 'items.status_name', 'items.effective_call_number', 'item_material_type.name', 'item_effective_location.name', 'pickup_service_point.name', 'retrieval_service_point.name', 'created_by_user.username', 'updated_by_user.username']
    * def thisRequest = fql([cond('requests.id', '$eq', requestId)])
    * def result = call runSyncQuery { entityTypeId: '#(collectionAnalysisEntityTypeId)', fqlQuery: '#(thisRequest)', fields: '#(fields)' }
    * match result.totalRecords == 1

    # 2. Check The Current Requester, Patron Group, Instance, Holdings, Item And Service Points
    * def row = result.content[0]
    * match row contains { 'requests.request_type': 'Recall', 'requests.status': 'Open - Not yet filled', 'users.barcode': '#(patronBarcode)', 'users.last_name': '#(patronLastName)', 'groups.group': '#(refData.patronGroupName)', 'instance.title': '#(instanceTitle)' }
    * match row contains { 'holdings_effective_location.name': '#(refData.holdingsLocationName)', 'items.barcode': '#(itemBarcode)', 'items.status_name': 'Checked out', 'items.effective_call_number': '#(callNumber)', 'item_material_type.name': '#(refData.materialTypeName)', 'item_effective_location.name': '#(refData.itemLocationName)' }
    * match row contains { 'pickup_service_point.name': '#(refData.pickupServicePointName)', 'retrieval_service_point.name': '#(refData.retrievalServicePointName)' }

    # 3. Check The Users Who Created And Last Updated The Request
    # The test user created the request through request storage
    * match row contains { 'created_by_user.username': '#(testUser.name)', 'updated_by_user.username': '#(testUser.name)' }

  @Positive
  Scenario: Collection Analysis Keeps Anonymized, Item-Less And Unresolved Requests With Empty Related Fields
    * def suffix = random_string()
    * def patronId = call uuid
    * def instanceId = call uuid
    * def holdingsId = call uuid
    * def itemId = call uuid
    * def anonymizedRequestId = call uuid
    * def titleRequestId = call uuid
    * def unresolvedRequestId = call uuid
    * def patronBarcode = 'RQANON' + suffix
    * def patronLastName = 'Anonymous ' + suffix
    * def instanceTitle = 'Anonymization title ' + suffix
    * def itemBarcode = 'RQANONITEM' + suffix

    # Prerequisites: three requests of one patron - a filled item-level request, a title-level request without an item, and a request whose holdings and item do not exist
    * def v = call createPatron { userId: '#(patronId)', barcode: '#(patronBarcode)', firstName: 'Dorothy', lastName: '#(patronLastName)', patronGroupId: '#(refData.patronGroupId)' }
    * def v = call createInstance { instanceId: '#(instanceId)', title: '#(instanceTitle)', instanceTypeId: '#(refData.instanceTypeId)' }
    * def v = call createHoldings { holdingsId: '#(holdingsId)', instanceId: '#(instanceId)', locationId: '#(refData.holdingsLocationId)', sourceId: '#(refData.holdingsSourceId)' }
    * def v = call createItem { itemId: '#(itemId)', holdingsId: '#(holdingsId)', barcode: '#(itemBarcode)', status: 'Available', callNumber: '#("QA76.8 .AN " + suffix)', materialTypeId: '#(refData.materialTypeId)', loanTypeId: '#(refData.loanTypeId)', locationId: '#(refData.itemLocationId)' }
    * def requester = { firstName: 'Dorothy', lastName: '#(patronLastName)', barcode: '#(patronBarcode)' }
    * def requestRows =
      """
      [
        { requestRecord: { id: '#(anonymizedRequestId)', requestLevel: 'Item', requestType: 'Page', status: 'Closed - Filled', requestDate: '2026-02-10T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', instanceId: '#(instanceId)', holdingsRecordId: '#(holdingsId)', itemId: '#(itemId)', requesterId: '#(patronId)', requester: '#(requester)' } },
        { requestRecord: { id: '#(titleRequestId)', requestLevel: 'Title', requestType: 'Hold', status: 'Open - Not yet filled', requestDate: '2026-02-11T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', position: 1, instanceId: '#(instanceId)', requesterId: '#(patronId)', requester: '#(requester)' } },
        { requestRecord: { id: '#(unresolvedRequestId)', requestLevel: 'Item', requestType: 'Hold', status: 'Open - Not yet filled', requestDate: '2026-02-12T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', position: 1, instanceId: '#(instanceId)', holdingsRecordId: '#(uuid())', itemId: '#(uuid())', requesterId: '#(patronId)', requester: '#(requester)' } }
      ]
      """
    * def v = call createRequest requestRows
    * table namedRequests
      | id                  | name                                |
      | anonymizedRequestId | 'Anonymized filled request'         |
      | titleRequestId      | 'Title-level request without item'  |
      | unresolvedRequestId | 'Request with missing holdings and item' |
    * def fields = ['requests.id', 'requests.status', 'requests.requester_barcode', 'users.barcode', 'groups.group', 'instance.title', 'holdings_effective_location.name', 'items.barcode']
    * def threeRequests = cond('requests.id', '$in', [anonymizedRequestId, titleRequestId, unresolvedRequestId])

    # 1. Check The Filled Request Before Anonymization
    * def filledRequestOnly = fql([cond('requests.id', '$eq', anonymizedRequestId)])
    * def result = call runSyncQuery { entityTypeId: '#(collectionAnalysisEntityTypeId)', fqlQuery: '#(filledRequestOnly)', fields: '#(fields)' }
    * match result.content[0] contains { 'requests.requester_barcode': '#(patronBarcode)', 'users.barcode': '#(patronBarcode)', 'groups.group': '#(refData.patronGroupName)' }

    # 2. Anonymize The Filled Request
    Given path 'anonymize-storage-requests'
    And request { requestIds: ['#(anonymizedRequestId)'] }
    When method POST
    Then status 200

    # 3. Query The Three Requests
    * def threeRequestsOnly = fql([threeRequests])
    * def result = call runSyncQuery { entityTypeId: '#(collectionAnalysisEntityTypeId)', fqlQuery: '#(threeRequestsOnly)', fields: '#(fields)' }
    * match result.totalRecords == 3
    * def actualRows = karate.map(result.content, function(row) { return compact({ request: firstWhere(namedRequests, 'id', row['requests.id']).name, status: row['requests.status'], requesterSnapshot: row['requests.requester_barcode'], currentRequester: row['users.barcode'], patronGroup: row['groups.group'], instance: row['instance.title'], holdingsLocation: row['holdings_effective_location.name'], item: row['items.barcode'] }) })
    # Empty cells: anonymization removed the requester, the title-level request has no item, the third request's holdings and item do not exist
    * table expectedRows
      | request                                  | status                  | requesterSnapshot | currentRequester | patronGroup             | instance      | holdingsLocation             | item        |
      | 'Anonymized filled request'              | 'Closed - Filled'       |                   |                  |                         | instanceTitle | refData.holdingsLocationName | itemBarcode |
      | 'Title-level request without item'       | 'Open - Not yet filled' | patronBarcode     | patronBarcode    | refData.patronGroupName | instanceTitle |                              |             |
      | 'Request with missing holdings and item' | 'Open - Not yet filled' | patronBarcode     | patronBarcode    | refData.patronGroupName | instanceTitle |                              |             |
    * match actualRows contains only expectedRows

    # 4. Filter By The Former Requester Barcode
    * def bySnapshotBarcode = fql([threeRequests, cond('requests.requester_barcode', '$eq', patronBarcode)])
    * def result = call runSyncQuery { entityTypeId: '#(collectionAnalysisEntityTypeId)', fqlQuery: '#(bySnapshotBarcode)', fields: '#(fields)' }
    * def foundBySnapshot = sortedNames(karate.map(result.content, function(row) { return firstWhere(namedRequests, 'id', row['requests.id']).name }))
    * match foundBySnapshot == ['Request with missing holdings and item', 'Title-level request without item']

    * def byCurrentBarcode = fql([threeRequests, cond('users.barcode', '$eq', patronBarcode)])
    * def result = call runSyncQuery { entityTypeId: '#(collectionAnalysisEntityTypeId)', fqlQuery: '#(byCurrentBarcode)', fields: '#(fields)' }
    * def foundByCurrent = sortedNames(karate.map(result.content, function(row) { return firstWhere(namedRequests, 'id', row['requests.id']).name }))
    * match foundByCurrent == ['Request with missing holdings and item', 'Title-level request without item']

  @Positive
  Scenario: Collection Analysis Separates Current Related Values From Request Snapshots
    * def suffix = random_string()
    * def patronId = call uuid
    * def instanceId = call uuid
    * def holdingsId = call uuid
    * def itemId = call uuid
    * def requestId = call uuid
    * def patronBarcode = 'RQSNAPSHOT' + suffix
    * def originalLastName = 'Original ' + suffix
    * def renamedLastName = 'Renamed ' + suffix
    * def originalItemBarcode = 'RQOLD' + suffix
    * def changedItemBarcode = 'RQNEW' + suffix

    # Prerequisites: an item-level hold whose requester and item snapshots were taken before the patron and the item changed
    * def v = call createPatron { userId: '#(patronId)', barcode: '#(patronBarcode)', firstName: 'Mary', lastName: '#(originalLastName)', patronGroupId: '#(refData.patronGroupId)' }
    * def v = call createInstance { instanceId: '#(instanceId)', title: '#("Snapshot title " + suffix)', instanceTypeId: '#(refData.instanceTypeId)' }
    * def v = call createHoldings { holdingsId: '#(holdingsId)', instanceId: '#(instanceId)', locationId: '#(refData.holdingsLocationId)', sourceId: '#(refData.holdingsSourceId)' }
    * def v = call createItem { itemId: '#(itemId)', holdingsId: '#(holdingsId)', barcode: '#(originalItemBarcode)', status: 'Checked out', callNumber: '#("QA76.7 .S5 " + suffix)', materialTypeId: '#(refData.materialTypeId)', loanTypeId: '#(refData.loanTypeId)', locationId: '#(refData.itemLocationId)' }
    * def requestRecord =
      """
      {
        id: '#(requestId)', requestLevel: 'Item', requestType: 'Hold', status: 'Open - Not yet filled',
        requestDate: '2026-02-10T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', position: 1,
        instanceId: '#(instanceId)', holdingsRecordId: '#(holdingsId)', itemId: '#(itemId)', requesterId: '#(patronId)',
        requester: { firstName: 'Mary', lastName: '#(originalLastName)', barcode: '#(patronBarcode)' },
        item: { barcode: '#(originalItemBarcode)' }
      }
      """
    * def v = call createRequest { requestRecord: '#(requestRecord)' }

    # 1. Rename The Requester
    Given path 'users', patronId
    When method GET
    Then status 200
    * def patron = response
    * set patron.personal.lastName = renamedLastName
    Given path 'users', patronId
    And request patron
    When method PUT
    Then status 204

    # 2. Change The Item Barcode
    Given path 'item-storage/items', itemId
    When method GET
    Then status 200
    * def item = response
    * set item.barcode = changedItemBarcode
    Given path 'item-storage/items', itemId
    And request item
    When method PUT
    Then status 204

    # 3. Query The Request With Its Snapshot And Current Values
    * def fields = ['requests.id', 'requests.requester_last_name', 'users.last_name', 'requests.item_barcode', 'items.barcode']
    * def thisRequest = fql([cond('requests.id', '$eq', requestId)])
    * def result = call runSyncQuery { entityTypeId: '#(collectionAnalysisEntityTypeId)', fqlQuery: '#(thisRequest)', fields: '#(fields)' }
    * match result.totalRecords == 1
    # Snapshot fields keep the values stored with the request; current fields follow the patron and item records
    * match result.content[0] contains { 'requests.requester_last_name': '#(originalLastName)', 'users.last_name': '#(renamedLastName)', 'requests.item_barcode': '#(originalItemBarcode)', 'items.barcode': '#(changedItemBarcode)' }

    # 4. Check That Snapshot And Current Fields Have Different Labels
    Given path 'entity-types', collectionAnalysisEntityTypeId
    When method GET
    Then status 200
    * def labelOf = function(name) { return firstWhere(response.columns, 'name', name).labelAlias }
    * def snapshotLastNameLabel = labelOf('requests.requester_last_name')
    * def currentLastNameLabel = labelOf('users.last_name')
    * def snapshotItemBarcodeLabel = labelOf('requests.item_barcode')
    * def currentItemBarcodeLabel = labelOf('items.barcode')
    * match snapshotLastNameLabel != currentLastNameLabel
    * match snapshotItemBarcodeLabel != currentItemBarcodeLabel
    # No two fields of the record type share a label
    * def labels = karate.map(response.columns, function(column) { return column.labelAlias })
    * def distinctLabels = karate.distinct(labels)
    * match labels == distinctLabels
