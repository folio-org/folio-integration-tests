# For FAT-29304 (UXPROD-5164: MODLISTS-282, MODFQMMGR-1181)
Feature: Request Lists Refresh, Page And Export Through The Lists Service

  Background:
    * print karate.info.scenarioName
    * url baseUrl
    * callonce login testUser
    * def testUserHeaders = { 'Content-Type': 'application/json', 'x-okapi-token': '#(okapitoken)', 'x-okapi-tenant': '#(testTenant)', 'Accept': '*/*' }
    * configure headers = testUserHeaders
    * configure retry = { count: 20, interval: 3000 }
    * def requestEntityTypeId = 'a969695a-6d91-5639-ba63-b6597b2954ed'
    * def collectionAnalysisEntityTypeId = '69096b80-0d66-4c5d-a47e-5ca70c0dacac'
    * def createRequestReferenceData = read('classpath:athena/mod-lists/features/util/create-request-reference-data.feature')
    * def createInstance = read('classpath:athena/mod-lists/features/util/create-instance.feature')
    * def createHoldings = read('classpath:athena/mod-lists/features/util/create-holdings.feature')
    * def createItem = read('classpath:athena/mod-lists/features/util/create-item.feature')
    * def createPatron = read('classpath:athena/mod-lists/features/util/create-patron.feature')
    * def createRequest = read('classpath:athena/mod-lists/features/util/create-request.feature')
    * def getFieldValueId = read('classpath:athena/mod-lists/features/util/get-field-value-id.feature')
    * def exportExistingList = read('classpath:athena/mod-lists/features/util/export-existing-list.feature')

    # FQL builders
    * def cond = function(field, operator, value) { return '{"' + field + '":{"' + operator + '":' + JSON.stringify(value) + '}}' }
    * def fql = function(conditions) { return '{"$and":[' + conditions.join(',') + ']}' }
    # List and CSV helpers
    * def isRefreshed = function(list, recordsCount) { return list.inProgressRefresh == null && list.successRefresh != null && list.successRefresh.recordsCount == recordsCount }
    * def rowContaining = function(rows, text) { return karate.filter(rows, function(row) { return row.indexOf(text) >= 0 })[0] }

  @Positive
  Scenario: Request List Refreshes, Pages, Exports And Picks Up New Requests Through The Lists Service
    * def suffix = random_string()
    * def instanceId = call uuid
    * def holdingsId = call uuid
    * def pageRequestId = call uuid
    * def holdRequestId = call uuid
    * def cancelledRequestId = call uuid
    * def anonymizedRequestId = call uuid
    * def pageRequesterBarcode = 'RQLPAGE' + suffix
    * def holdRequesterBarcode = 'RQLHOLD' + suffix
    * def cancelledRequesterBarcode = 'RQLCANCEL' + suffix
    * def anonymizedRequesterBarcode = 'RQLANON' + suffix

    # Prerequisites: four requests on one instance, the filled one anonymized
    # Storage needs the holdings record on item-level requests and the requester on open requests
    * def requestRows =
      """
      [
        { requestRecord: { id: '#(pageRequestId)', requestLevel: 'Item', requestType: 'Page', status: 'Open - Not yet filled', requestDate: '2026-02-10T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', position: 1, instanceId: '#(instanceId)', holdingsRecordId: '#(holdingsId)', itemId: '#(uuid())', requesterId: '#(uuid())', requester: { firstName: 'Ada', lastName: '#("Page " + suffix)', barcode: '#(pageRequesterBarcode)' } } },
        { requestRecord: { id: '#(holdRequestId)', requestLevel: 'Title', requestType: 'Hold', status: 'Open - Awaiting pickup', requestDate: '2026-02-11T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', position: 2, instanceId: '#(instanceId)', requesterId: '#(uuid())', requester: { firstName: 'Grace', lastName: '#("Hold " + suffix)', barcode: '#(holdRequesterBarcode)' } } },
        { requestRecord: { id: '#(cancelledRequestId)', requestLevel: 'Title', requestType: 'Hold', status: 'Closed - Cancelled', requestDate: '2026-02-12T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', instanceId: '#(instanceId)', requesterId: '#(uuid())', requester: { firstName: 'Alan', lastName: '#("Cancel " + suffix)', barcode: '#(cancelledRequesterBarcode)' } } },
        { requestRecord: { id: '#(anonymizedRequestId)', requestLevel: 'Item', requestType: 'Page', status: 'Closed - Filled', requestDate: '2026-02-13T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', instanceId: '#(instanceId)', holdingsRecordId: '#(holdingsId)', itemId: '#(uuid())', requesterId: '#(uuid())', requester: { firstName: 'Dorothy', lastName: '#("Filled " + suffix)', barcode: '#(anonymizedRequesterBarcode)' } } }
      ]
      """
    * def v = call createRequest requestRows
    Given path 'anonymize-storage-requests'
    And request { requestIds: ['#(anonymizedRequestId)'] }
    When method POST
    Then status 200

    # 1. Create A List Of The Requests On The Instance
    * def fields = ['id', 'request_level', 'request_type', 'status', 'requester_barcode']
    * def onInstance = fql([cond('instance_id', '$eq', instanceId)])
    * def listRequest = { name: '#("Requests on one instance " + suffix)', description: 'Requests of one instance', entityTypeId: '#(requestEntityTypeId)', fqlQuery: '#(onInstance)', fields: '#(fields)', isActive: true, isPrivate: false }
    * def postCall = call postList
    * def listId = postCall.listId

    # 2. Refresh The List
    * def v = call refreshList { listId: '#(listId)' }
    Given path 'lists', listId
    And retry until isRefreshed(response, 4)
    When method GET
    Then status 200

    # 3. Page Through The List Contents
    Given path 'lists', listId, 'contents'
    And params { offset: 0, size: 2, fields: '#(fields)' }
    When method GET
    Then status 200
    And match $.totalRecords == 4
    And match $.content == '#[2]'
    * def firstPageIds = $.content[*].id

    Given path 'lists', listId, 'contents'
    And params { offset: 2, size: 2, fields: '#(fields)' }
    When method GET
    Then status 200
    And match $.content == '#[2]'
    * def secondPageIds = $.content[*].id
    # The two pages together hold each request exactly once
    * def pagedIds = karate.append(firstPageIds, secondPageIds)
    * match pagedIds contains only ['#(pageRequestId)', '#(holdRequestId)', '#(cancelledRequestId)', '#(anonymizedRequestId)']

    # 4. Export The List As CSV
    Given path 'entity-types', requestEntityTypeId
    When method GET
    Then status 200
    * def entityTypeColumns = response.columns
    # CSV headers use column labels in entity type order, with em and en dashes replaced by hyphens
    * def csvHeaderFor = function(names) { var labels = []; karate.forEach(entityTypeColumns, function(column) { if (names.indexOf(column.name) >= 0) labels.push(column.labelAlias.replace(/[—–]/g, '-')) }); return labels }
    * def expectedHeader = csvHeaderFor(fields)
    * def requestExport = call exportExistingList { listId: '#(listId)', fields: '#(fields)' }
    * match requestExport.csvHeader == expectedHeader
    * match requestExport.csvRows == '#[4]'
    * def pageRow = rowContaining(requestExport.csvRows, pageRequestId)
    * def holdRow = rowContaining(requestExport.csvRows, holdRequestId)
    * def cancelledRow = rowContaining(requestExport.csvRows, cancelledRequestId)
    * def anonymizedRow = rowContaining(requestExport.csvRows, anonymizedRequestId)
    * match pageRow contains pageRequesterBarcode
    * match holdRow contains holdRequesterBarcode
    * match cancelledRow contains cancelledRequesterBarcode
    # Anonymization removed the requester, so the export does not bring the barcode back
    * match anonymizedRow contains 'Closed - Filled'
    * match anonymizedRow !contains anonymizedRequesterBarcode

    # 5. Add A Request To The Instance And Refresh The List Again
    * def laterRequestId = call uuid
    * def laterRequest = { id: '#(laterRequestId)', requestLevel: 'Title', requestType: 'Hold', status: 'Open - Not yet filled', requestDate: '2026-02-14T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', instanceId: '#(instanceId)', requesterId: '#(uuid())', requester: { firstName: 'Katherine', lastName: '#("Later " + suffix)', barcode: '#("RQLLATER" + suffix)' } }
    * def v = call createRequest { requestRecord: '#(laterRequest)' }
    * def v = call refreshList { listId: '#(listId)' }
    Given path 'lists', listId
    And retry until isRefreshed(response, 5)
    When method GET
    Then status 200

    # 6. Check That The List Now Holds The New Request Too
    Given path 'lists', listId, 'contents'
    And params { offset: 0, size: 10, fields: '#(fields)' }
    When method GET
    Then status 200
    And match $.totalRecords == 5
    And match $.content[*].id contains only ['#(pageRequestId)', '#(holdRequestId)', '#(cancelledRequestId)', '#(anonymizedRequestId)', '#(laterRequestId)']

  @Positive
  Scenario: One List Combines Patron Group, Cancellation Reason And Effective Call Number
    * def suffix = random_string()
    * def patronId = call uuid
    * def instanceId = call uuid
    * def holdingsId = call uuid
    * def itemId = call uuid
    * def cancelledRequestId = call uuid
    * def openRequestId = call uuid
    * def callNumber = 'QA76.5 .LIST ' + suffix

    # Prerequisites: a patron of the request patron group with a cancelled and an open request on one item
    * def refData = call createRequestReferenceData { suffix: '#(suffix)' }
    * def v = call createPatron { userId: '#(patronId)', barcode: '#("RQLIST" + suffix)', firstName: 'Hedy', lastName: '#("Lamarr " + suffix)', patronGroupId: '#(refData.patronGroupId)' }
    * def v = call createInstance { instanceId: '#(instanceId)', title: '#("List analysis title " + suffix)', instanceTypeId: '#(refData.instanceTypeId)' }
    * def v = call createHoldings { holdingsId: '#(holdingsId)', instanceId: '#(instanceId)', locationId: '#(refData.holdingsLocationId)', sourceId: '#(refData.holdingsSourceId)' }
    * def v = call createItem { itemId: '#(itemId)', holdingsId: '#(holdingsId)', barcode: '#("RQLISTITEM" + suffix)', status: 'Available', callNumber: '#(callNumber)', materialTypeId: '#(refData.materialTypeId)', loanTypeId: '#(refData.loanTypeId)', locationId: '#(refData.itemLocationId)' }
    * def requestRows =
      """
      [
        { requestRecord: { id: '#(cancelledRequestId)', requestLevel: 'Item', requestType: 'Hold', status: 'Closed - Cancelled', requestDate: '2026-02-10T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', instanceId: '#(instanceId)', holdingsRecordId: '#(holdingsId)', itemId: '#(itemId)', requesterId: '#(patronId)', cancellationReasonId: '#(refData.cancellationReasonId)', cancelledDate: '2026-02-11T12:00:00.000+00:00' } },
        { requestRecord: { id: '#(openRequestId)', requestLevel: 'Item', requestType: 'Hold', status: 'Open - Not yet filled', requestDate: '2026-02-12T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', position: 1, instanceId: '#(instanceId)', holdingsRecordId: '#(holdingsId)', itemId: '#(itemId)', requesterId: '#(patronId)' } }
      ]
      """
    * def v = call createRequest requestRows

    # 1. Find The Cancellation Reason Option
    * def reasonOption = call getFieldValueId { entityTypeId: '#(collectionAnalysisEntityTypeId)', field: 'cancellation_reason.name', label: '#(refData.cancellationReasonName)' }

    # 2. Create A List Filtered By Patron Group, Cancellation Reason And Effective Call Number
    * def fields = ['requests.id', 'requests.status', 'groups.group', 'cancellation_reason.name', 'items.effective_call_number']
    * def combinedFilter = fql([cond('requests.instance_id', '$eq', instanceId), cond('groups.group', '$eq', refData.patronGroupName), cond('cancellation_reason.name', '$eq', reasonOption.valueId), cond('items.effective_call_number', '$eq', callNumber)])
    * def listRequest = { name: '#("Cancelled requests by patron group " + suffix)', description: 'Patron group, cancellation reason and call number', entityTypeId: '#(collectionAnalysisEntityTypeId)', fqlQuery: '#(combinedFilter)', fields: '#(fields)', isActive: true, isPrivate: false }
    * def postCall = call postList
    * def listId = postCall.listId

    # 3. Refresh The List
    * def v = call refreshList { listId: '#(listId)' }
    Given path 'lists', listId
    And retry until isRefreshed(response, 1)
    When method GET
    Then status 200

    # 4. Check The List Contents
    Given path 'lists', listId, 'contents'
    And params { offset: 0, size: 10, fields: '#(fields)' }
    When method GET
    Then status 200
    And match $.totalRecords == 1
    And match $.content[0] contains { 'requests.id': '#(cancelledRequestId)', 'requests.status': 'Closed - Cancelled', 'groups.group': '#(refData.patronGroupName)', 'cancellation_reason.name': '#(refData.cancellationReasonName)', 'items.effective_call_number': '#(callNumber)' }

    # 5. Export The List As CSV
    * def combinedExport = call exportExistingList { listId: '#(listId)', fields: '#(fields)' }
    * match combinedExport.csvRows == '#[1]'
    * match combinedExport.csvRows[0] contains refData.patronGroupName
    * match combinedExport.csvRows[0] contains refData.cancellationReasonName
    * match combinedExport.csvRows[0] contains callNumber
