# For FAT-29304 (UXPROD-5164: MODFQMMGR-1180)
Feature: Requests With Item Status Compares Request Status With The Current Item

  Background:
    * print karate.info.scenarioName
    * url baseUrl
    * callonce login testUser
    * configure headers = { 'Content-Type': 'application/json', 'x-okapi-token': '#(okapitoken)', 'x-okapi-tenant': '#(testTenant)', 'Accept': '*/*' }
    * def itemReconciliationEntityTypeId = 'b542ecf0-49ed-4ef9-8515-29b99a3b84de'
    * def collectionAnalysisEntityTypeId = '69096b80-0d66-4c5d-a47e-5ca70c0dacac'
    * def createInstance = read('classpath:athena/mod-fqm-manager/features/util/create-instance.feature')
    * def createHoldings = read('classpath:athena/mod-fqm-manager/features/util/create-holdings.feature')
    * def createItem = read('classpath:athena/mod-fqm-manager/features/util/create-item.feature')
    * def createRequest = read('classpath:athena/mod-fqm-manager/features/util/create-request.feature')
    * def runSyncQuery = read('classpath:athena/mod-fqm-manager/features/util/run-sync-query.feature')
    * def referenceSuffix = random_string()
    * def refData = callonce read('classpath:athena/mod-fqm-manager/features/util/create-request-reference-data.feature') { suffix: '#(referenceSuffix)' }

    # FQL builders
    * def cond = function(field, operator, value) { return '{"' + field + '":{"' + operator + '":' + JSON.stringify(value) + '}}' }
    * def fql = function(conditions) { return '{"$and":[' + conditions.join(',') + ']}' }
    # Result helpers: empty fields are left out, so an expected row lists only the fields that have a value
    # A field of a missing joined record can come back as an empty string instead of null (the item call number does)
    * def firstWhere = function(rows, field, value) { return karate.filter(rows, function(row) { return row[field] == value })[0] }
    * def compact = function(object) { var result = {}; for (var key in object) { if (object[key] != null && object[key] !== '') result[key] = object[key] } return result }
    * def sortedNames = function(names) { return karate.sort(names, function(name) { return name }) }

  @Positive
  Scenario: Reconciliation Shows Current Item Data For Item-Level Requests And Keeps Title-Level Requests Without An Item
    * def suffix = random_string()
    * def instanceId = call uuid
    * def holdingsId = call uuid
    * def itemId = call uuid
    * def firstItemRequestId = call uuid
    * def secondItemRequestId = call uuid
    * def titleRequestId = call uuid
    * def requesterId = call uuid
    * def itemBarcode = 'RQREC' + suffix
    * def callNumber = 'QA76.73 .R43 ' + suffix

    # Prerequisites: a checked-out item on the reserve shelf with two item-level requests in its queue, and a title-level request without an item
    # Storage needs the requester on open requests
    * def v = call createInstance { instanceId: '#(instanceId)', title: '#("Reconciliation title " + suffix)', instanceTypeId: '#(refData.instanceTypeId)' }
    * def v = call createHoldings { holdingsId: '#(holdingsId)', instanceId: '#(instanceId)', locationId: '#(refData.holdingsLocationId)', sourceId: '#(refData.holdingsSourceId)' }
    * def v = call createItem { itemId: '#(itemId)', holdingsId: '#(holdingsId)', barcode: '#(itemBarcode)', status: 'Checked out', callNumber: '#(callNumber)', materialTypeId: '#(refData.materialTypeId)', loanTypeId: '#(refData.loanTypeId)', locationId: '#(refData.itemLocationId)' }
    * def requestRows =
      """
      [
        { requestRecord: { id: '#(firstItemRequestId)', requestLevel: 'Item', requestType: 'Recall', status: 'Open - Not yet filled', requestDate: '2026-02-10T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', position: 1, instanceId: '#(instanceId)', holdingsRecordId: '#(holdingsId)', itemId: '#(itemId)', requesterId: '#(requesterId)', pickupServicePointId: '#(refData.pickupServicePointId)', item: { barcode: '#(itemBarcode)', retrievalServicePointId: '#(refData.retrievalServicePointId)' } } },
        { requestRecord: { id: '#(secondItemRequestId)', requestLevel: 'Item', requestType: 'Hold', status: 'Open - Not yet filled', requestDate: '2026-02-11T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', position: 2, instanceId: '#(instanceId)', holdingsRecordId: '#(holdingsId)', itemId: '#(itemId)', requesterId: '#(requesterId)', pickupServicePointId: '#(refData.pickupServicePointId)', item: { barcode: '#(itemBarcode)', retrievalServicePointId: '#(refData.retrievalServicePointId)' } } },
        { requestRecord: { id: '#(titleRequestId)', requestLevel: 'Title', requestType: 'Hold', status: 'Open - Not yet filled', requestDate: '2026-02-12T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', position: 3, instanceId: '#(instanceId)', requesterId: '#(requesterId)', pickupServicePointId: '#(refData.pickupServicePointId)' } }
      ]
      """
    * def v = call createRequest requestRows
    * table namedRequests
      | id                  | name                        |
      | firstItemRequestId  | 'First item-level request'  |
      | secondItemRequestId | 'Second item-level request' |
      | titleRequestId      | 'Title-level request'       |

    # 1. Query The Three Requests With Item, Location And Service Point Fields
    * def fields = ['requests.id', 'requests.request_level', 'requests.status', 'items.status_name', 'items.barcode', 'items.effective_call_number', 'item_material_type.name', 'item_effective_location.name', 'pickup_service_point.name', 'retrieval_service_point.name']
    * def threeRequests = fql([cond('requests.id', '$in', [firstItemRequestId, secondItemRequestId, titleRequestId])])
    * def result = call runSyncQuery { entityTypeId: '#(itemReconciliationEntityTypeId)', fqlQuery: '#(threeRequests)', fields: '#(fields)' }

    # 2. Check That Each Request Is Returned Once With The Current Item Data
    * match result.totalRecords == 3
    * def actualRows = karate.map(result.content, function(row) { return compact({ request: firstWhere(namedRequests, 'id', row['requests.id']).name, level: row['requests.request_level'], status: row['requests.status'], itemStatus: row['items.status_name'], itemBarcode: row['items.barcode'], callNumber: row['items.effective_call_number'], materialType: row['item_material_type.name'], itemLocation: row['item_effective_location.name'], pickup: row['pickup_service_point.name'], retrieval: row['retrieval_service_point.name'] }) })
    # The title-level request has no item, so its item, location and retrieval cells are empty
    * table expectedRows
      | request                     | level   | status                  | itemStatus    | itemBarcode | callNumber | materialType             | itemLocation             | pickup                         | retrieval                         |
      | 'First item-level request'  | 'Item'  | 'Open - Not yet filled' | 'Checked out' | itemBarcode | callNumber | refData.materialTypeName | refData.itemLocationName | refData.pickupServicePointName | refData.retrievalServicePointName |
      | 'Second item-level request' | 'Item'  | 'Open - Not yet filled' | 'Checked out' | itemBarcode | callNumber | refData.materialTypeName | refData.itemLocationName | refData.pickupServicePointName | refData.retrievalServicePointName |
      | 'Title-level request'       | 'Title' | 'Open - Not yet filled' |               |             |            |                          |                          | refData.pickupServicePointName |                                   |
    * match actualRows contains only expectedRows

  @Positive
  Scenario: Reconciliation Finds Open Requests On Available, Missing Or Aged To Lost Items
    * def suffix = random_string()
    * def instanceId = call uuid
    * def holdingsId = call uuid
    * def availableItemId = call uuid
    * def checkedOutItemId = call uuid
    * def missingItemId = call uuid
    * def agedToLostItemId = call uuid
    * def onAvailableItemId = call uuid
    * def filledOnAvailableItemId = call uuid
    * def onCheckedOutItemId = call uuid
    * def onMissingItemId = call uuid
    * def onAgedToLostItemId = call uuid
    * def requesterId = call uuid

    # Prerequisites: four items with different statuses, each with an unfilled request, and a filled request on the available item
    * def v = call createInstance { instanceId: '#(instanceId)', title: '#("Reconciliation statuses " + suffix)', instanceTypeId: '#(refData.instanceTypeId)' }
    * def v = call createHoldings { holdingsId: '#(holdingsId)', instanceId: '#(instanceId)', locationId: '#(refData.holdingsLocationId)', sourceId: '#(refData.holdingsSourceId)' }
    * table items
      | itemId           | holdingsId | barcode            | status         | callNumber               | materialTypeId         | loanTypeId         | locationId             |
      | availableItemId  | holdingsId | 'RQAVAIL' + suffix | 'Available'    | 'QA76.1 .AV ' + suffix   | refData.materialTypeId | refData.loanTypeId | refData.itemLocationId |
      | checkedOutItemId | holdingsId | 'RQOUT' + suffix   | 'Checked out'  | 'QA76.2 .OUT ' + suffix  | refData.materialTypeId | refData.loanTypeId | refData.itemLocationId |
      | missingItemId    | holdingsId | 'RQMISS' + suffix  | 'Missing'      | 'QA76.3 .MISS ' + suffix | refData.materialTypeId | refData.loanTypeId | refData.itemLocationId |
      | agedToLostItemId | holdingsId | 'RQLOST' + suffix  | 'Aged to lost' | 'QA76.4 .LOST ' + suffix | refData.materialTypeId | refData.loanTypeId | refData.itemLocationId |
    * def v = call createItem items
    # The filled request has no queue position: positions are unique per item. Storage needs the requester on open requests
    * table itemRequests
      | requestId               | itemId           | status                  | position |
      | onAvailableItemId       | availableItemId  | 'Open - Not yet filled' | 1        |
      | filledOnAvailableItemId | availableItemId  | 'Closed - Filled'       |          |
      | onCheckedOutItemId      | checkedOutItemId | 'Open - Not yet filled' | 1        |
      | onMissingItemId         | missingItemId    | 'Open - Not yet filled' | 1        |
      | onAgedToLostItemId      | agedToLostItemId | 'Open - Not yet filled' | 1        |
    * def toRequestRow = function(row) { var record = { id: row.requestId, requestLevel: 'Item', requestType: 'Hold', status: row.status, requestDate: '2026-02-10T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', instanceId: instanceId, holdingsRecordId: holdingsId, itemId: row.itemId, requesterId: requesterId }; if (row.position != null) record.position = row.position; return { requestRecord: record } }
    * def requestRows = karate.map(itemRequests, toRequestRow)
    * def v = call createRequest requestRows
    * table namedRequests
      | id                      | name                                    |
      | onAvailableItemId       | 'Unfilled request on available item'    |
      | filledOnAvailableItemId | 'Filled request on available item'      |
      | onCheckedOutItemId      | 'Unfilled request on checked out item'  |
      | onMissingItemId         | 'Unfilled request on missing item'      |
      | onAgedToLostItemId      | 'Unfilled request on aged to lost item' |
    * def namesIn = function(rows) { return sortedNames(karate.map(rows, function(row) { return firstWhere(namedRequests, 'id', row['requests.id']).name })) }
    * def onInstance = cond('requests.instance_id', '$eq', instanceId)

    # 1. Find Unfilled Requests On Available Items
    * def mismatchFilter = fql([onInstance, cond('items.status_name', '$eq', 'Available'), cond('requests.status', '$eq', 'Open - Not yet filled')])
    * def result = call runSyncQuery { entityTypeId: '#(itemReconciliationEntityTypeId)', fqlQuery: '#(mismatchFilter)', fields: ['requests.id', 'requests.status', 'items.status_name'] }
    * def foundRequests = namesIn(result.content)
    * match foundRequests == ['Unfilled request on available item']

    # 2. Find Open Requests Stuck On Missing Or Aged To Lost Items
    * def stuckFilter = fql([onInstance, cond('items.status_name', '$in', ['Missing', 'Aged to lost']), cond('requests.status', '$in', ['Open - Not yet filled', 'Open - Awaiting pickup', 'Open - In transit', 'Open - Awaiting delivery'])])
    * def result = call runSyncQuery { entityTypeId: '#(itemReconciliationEntityTypeId)', fqlQuery: '#(stuckFilter)', fields: ['requests.id', 'requests.status', 'items.status_name'] }
    * def foundRequests = namesIn(result.content)
    * match foundRequests == ['Unfilled request on aged to lost item', 'Unfilled request on missing item']

  @Positive
  Scenario: Cancellation Reason Name Is Resolved In Both Request Composites
    * def cancelledRequestId = call uuid
    * def openRequestId = call uuid
    * def instanceId = call uuid
    * def requesterId = call uuid

    # Prerequisites: a cancelled title-level request with the seeded cancellation reason and an open one without a reason
    * def requestRows =
      """
      [
        { requestRecord: { id: '#(cancelledRequestId)', requestLevel: 'Title', requestType: 'Hold', status: 'Closed - Cancelled', requestDate: '2026-02-10T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', instanceId: '#(instanceId)', requesterId: '#(requesterId)', cancellationReasonId: '#(refData.cancellationReasonId)', cancellationAdditionalInformation: 'Found a copy elsewhere', cancelledDate: '2026-02-11T12:00:00.000+00:00' } },
        { requestRecord: { id: '#(openRequestId)', requestLevel: 'Title', requestType: 'Hold', status: 'Open - Not yet filled', requestDate: '2026-02-10T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', instanceId: '#(instanceId)', requesterId: '#(requesterId)' } }
      ]
      """
    * def v = call createRequest requestRows
    * def fields = ['requests.id', 'requests.status', 'requests.cancellation_additional_information', 'cancellation_reason.name']
    * def bothRequests = cond('requests.id', '$in', [cancelledRequestId, openRequestId])
    * def bothRequestsOnly = fql([bothRequests])

    # 1. Check The Cancellation Reason Options
    Given path 'entity-types', itemReconciliationEntityTypeId, 'field-values'
    And param field = 'cancellation_reason.name'
    When method GET
    Then status 200
    And match $.content contains { value: '#(refData.cancellationReasonId)', label: '#(refData.cancellationReasonName)' }

    # 2. Query Both Requests In Requests With Item Status
    * def result = call runSyncQuery { entityTypeId: '#(itemReconciliationEntityTypeId)', fqlQuery: '#(bothRequestsOnly)', fields: '#(fields)' }
    * match result.totalRecords == 2
    * def cancelledRow = firstWhere(result.content, 'requests.id', cancelledRequestId)
    * def openRow = firstWhere(result.content, 'requests.id', openRequestId)
    * match cancelledRow contains { 'cancellation_reason.name': '#(refData.cancellationReasonName)', 'requests.cancellation_additional_information': 'Found a copy elsewhere' }
    * match openRow contains { 'cancellation_reason.name': '##null' }

    # 3. Filter By The Cancellation Reason
    # The filter sends the option value (the reason UUID), like the query builder
    * def reasonFilter = fql([bothRequests, cond('cancellation_reason.name', '$eq', refData.cancellationReasonId)])
    * def result = call runSyncQuery { entityTypeId: '#(itemReconciliationEntityTypeId)', fqlQuery: '#(reasonFilter)', fields: '#(fields)' }
    * def filteredIds = karate.map(result.content, function(row) { return row['requests.id'] })
    * match filteredIds == ['#(cancelledRequestId)']

    # 4. Query Both Requests In Requests With Related Records
    * def result = call runSyncQuery { entityTypeId: '#(collectionAnalysisEntityTypeId)', fqlQuery: '#(bothRequestsOnly)', fields: '#(fields)' }
    * match result.totalRecords == 2
    * def cancelledRow = firstWhere(result.content, 'requests.id', cancelledRequestId)
    * def openRow = firstWhere(result.content, 'requests.id', openRequestId)
    * match cancelledRow contains { 'cancellation_reason.name': '#(refData.cancellationReasonName)' }
    * match openRow contains { 'cancellation_reason.name': '##null' }
