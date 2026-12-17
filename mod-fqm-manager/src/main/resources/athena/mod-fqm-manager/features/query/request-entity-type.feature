# For FAT-29304 (UXPROD-5164: CIRCSTORE-687, MODFQMMGR-1091)
Feature: Request Record Type Returns Item-Level And Title-Level Requests With The Approved Fields

  Background:
    * print karate.info.scenarioName
    * url baseUrl
    * callonce login testUser
    * configure headers = { 'Content-Type': 'application/json', 'x-okapi-token': '#(okapitoken)', 'x-okapi-tenant': '#(testTenant)', 'Accept': '*/*' }
    * def requestEntityTypeId = 'a969695a-6d91-5639-ba63-b6597b2954ed'
    * def itemReconciliationEntityTypeId = 'b542ecf0-49ed-4ef9-8515-29b99a3b84de'
    * def collectionAnalysisEntityTypeId = '69096b80-0d66-4c5d-a47e-5ca70c0dacac'
    * def cancellationReasonEntityTypeId = 'c2eb70b0-9391-5015-8ed6-b3e01adeefe8'
    * def createRequest = read('classpath:athena/mod-fqm-manager/features/util/create-request.feature')
    * def runSyncQuery = read('classpath:athena/mod-fqm-manager/features/util/run-sync-query.feature')

    # FQL builders
    * def cond = function(field, operator, value) { return '{"' + field + '":{"' + operator + '":' + JSON.stringify(value) + '}}' }
    * def fql = function(conditions) { return '{"$and":[' + conditions.join(',') + ']}' }
    # Result helpers
    * def firstWhere = function(rows, field, value) { return karate.filter(rows, function(row) { return row[field] == value })[0] }
    * def namesOf = function(column) { return karate.map(column.values, function(option) { return option.value }) }
    * def sortedNames = function(names) { return karate.sort(names, function(name) { return name }) }

  @Positive
  Scenario: Request Record Type Exposes The Approved Fields With Technical Fields Hidden
    # 1. Open The List Of Record Types
    Given path 'entity-types'
    When method GET
    Then status 200
    And match $.entityTypes[*].id contains ['#(requestEntityTypeId)', '#(itemReconciliationEntityTypeId)', '#(collectionAnalysisEntityTypeId)']
    * def requestSummary = firstWhere(response.entityTypes, 'id', requestEntityTypeId)
    And match requestSummary.label == 'Request'
    # The cancellation reason record type only supports the request record types, so it is not offered
    And match $.entityTypes[*].id !contains cancellationReasonEntityTypeId

    # 2. Open The Request Record Type
    Given path 'entity-types', requestEntityTypeId
    When method GET
    Then status 200
    And match $.name == 'mod_circulation_storage__request'
    And match response contains { labelAlias: 'Request', description: 'Patron requests for instances, holdings, or items, including their status, fulfillment, and cancellation details', private: false, requiredPermissions: ['circulation-storage.requests.collection.get'], defaultSort: [{ columnName: 'id', direction: 'ASC' }] }
    * def offeredColumns = response.columns
    * def offeredNames = karate.map(offeredColumns, function(column) { return column.name })
    * def defaultNames = karate.map(karate.filter(offeredColumns, function(column) { return column.visibleByDefault }), function(column) { return column.name })
    # The ten default columns agreed on CIRCSTORE-687 (comment of 9 Dec 2026)
    And match defaultNames contains only ['fulfillment_preference', 'instance_title', 'search_index_pickup_service_point_name', 'request_date', 'request_level', 'request_type', 'requester_barcode', 'requester_first_name', 'requester_last_name', 'status']

    # 3. Check The Labels Of The Fields Offered To Users
    * def labelsOf = function(columns) { var labels = {}; karate.forEach(columns, function(column) { labels[column.name] = column.labelAlias }); return labels }
    * def offeredLabels = labelsOf(offeredColumns)
    * def expectedLabels =
      """
      {
        id: 'UUID', request_level: 'Request level', request_type: 'Request type', request_date: 'Request date', status: 'Status',
        fulfillment_preference: 'Fulfillment preference', request_expiration_date: 'Request expiration date',
        hold_shelf_expiration_date: 'Hold shelf expiration date', position: 'Queue position', patron_comments: 'Patron comments',
        instance_id: 'Instance UUID', instance_title: 'Instance title', item_barcode: 'Item barcode',
        item_retrieval_service_point_name: 'Item retrieval service point name', search_index_pickup_service_point_name: 'Pickup service point name',
        requester_first_name: 'Requester first name', requester_middle_name: 'Requester middle name', requester_last_name: 'Requester last name',
        requester_barcode: 'Requester barcode', proxy_first_name: 'Proxy first name', proxy_last_name: 'Proxy last name',
        proxy_barcode: 'Proxy barcode', cancelled_date: 'Cancelled date', tags_tag_list: 'Tags'
      }
      """
    And match offeredLabels contains expectedLabels

    # 4. Check That Technical Fields Are Not Offered
    * def technicalFields = ['requester_id', 'proxy_user_id', 'holdings_record_id', 'item_id', 'cancellation_reason_id', 'pickup_service_point_id', 'item_retrieval_service_point_id', 'item_item_effective_location_id', 'metadata_created_by_user_id', 'metadata_updated_by_user_id', 'jsonb']
    * def offeredTechnicalFields = karate.filter(technicalFields, function(name) { return offeredNames.indexOf(name) >= 0 })
    And match offeredTechnicalFields == []

    # 5. Check That The Technical Fields Exist As Hidden Join Keys
    Given path 'entity-types', requestEntityTypeId
    And param includeHidden = true
    When method GET
    Then status 200
    * def allColumns = response.columns
    * def hiddenNames = karate.map(karate.filter(allColumns, function(column) { return column.hidden }), function(column) { return column.name })
    And match hiddenNames contains only technicalFields
    # The raw record stays hidden and cannot be offered for filtering: accepted instead of includeJsonbField = false (CIRCSTORE-687 comment of 9 Dec 2026)
    * def rawRecordColumn = firstWhere(allColumns, 'name', 'jsonb')
    And match rawRecordColumn contains { hidden: true, queryable: false, visibleByDefault: false }
    # The deprecated requester and proxy patron group snapshots are not generated
    * def patronGroupColumns = karate.filter(allColumns, function(column) { return column.name.indexOf('patron_group') >= 0 })
    And match patronGroupColumns == []
    # Other request fields left out of the record type are not generated either, not even as hidden fields
    * def leftOutFields = ['requester_patron_group', 'proxy_patron_group', 'ecs_request_phase', 'cancelled_by_user_id', 'delivery_address_type_id', 'print_details_print_count', 'print_details_requester_id', 'print_details_is_printed', 'print_details_print_event_date', 'awaiting_pickup_request_closed_date', 'search_index_shelving_order', 'is_dcb_re_request_cancellation']
    * def allNames = karate.map(allColumns, function(column) { return column.name })
    * def generatedLeftOutFields = karate.filter(leftOutFields, function(name) { return allNames.indexOf(name) >= 0 })
    And match generatedLeftOutFields == []

    # 6. Check The Values Offered For Type, Status, Level And Fulfillment Preference
    * def requestTypes = namesOf(firstWhere(allColumns, 'name', 'request_type'))
    * def statuses = namesOf(firstWhere(allColumns, 'name', 'status'))
    * def requestLevels = namesOf(firstWhere(allColumns, 'name', 'request_level'))
    * def fulfillmentPreferences = namesOf(firstWhere(allColumns, 'name', 'fulfillment_preference'))
    And match requestTypes contains only ['Hold', 'Recall', 'Page']
    And match statuses contains only ['Open - Not yet filled', 'Open - Awaiting pickup', 'Open - In transit', 'Open - Awaiting delivery', 'Closed - Filled', 'Closed - Cancelled', 'Closed - Unfilled', 'Closed - Pickup expired']
    And match requestLevels contains only ['Item', 'Title']
    And match fulfillmentPreferences contains only ['Hold Shelf', 'Delivery']

  @Positive
  Scenario: Item-Level And Title-Level Requests Are Returned Together With Values Matching Storage
    * def suffix = random_string()
    * def instanceId = call uuid
    * def holdingsId = call uuid
    * def itemId = call uuid
    * def requesterId = call uuid
    * def pickupServicePointId = call uuid
    * def itemLevelRequestId = call uuid
    * def titleLevelRequestId = call uuid
    * def instanceTitle = 'Request record type title ' + suffix
    * def itemBarcode = 'RQITEM' + suffix
    * def requesterBarcode = 'RQPATRON' + suffix
    * def requesterLastName = 'Lovelace ' + suffix

    # Prerequisites: an item-level page request and a title-level hold request without an item, on the same instance
    * def requestRows =
      """
      [
        { requestRecord: {
            id: '#(itemLevelRequestId)', requestLevel: 'Item', requestType: 'Page', status: 'Open - Not yet filled',
            requestDate: '2026-02-10T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', position: 1,
            requestExpirationDate: '2026-03-10T12:00:00.000+00:00', holdShelfExpirationDate: '2026-02-20T12:00:00.000+00:00',
            instanceId: '#(instanceId)', holdingsRecordId: '#(holdingsId)', itemId: '#(itemId)',
            requesterId: '#(requesterId)', pickupServicePointId: '#(pickupServicePointId)', patronComments: 'Needed for a seminar',
            instance: { title: '#(instanceTitle)' },
            item: { barcode: '#(itemBarcode)', retrievalServicePointName: 'Stacks retrieval desk' },
            requester: { firstName: 'Ada', middleName: 'King', lastName: '#(requesterLastName)', barcode: '#(requesterBarcode)' },
            searchIndex: { pickupServicePointName: 'Main circulation desk', callNumberComponents: { prefix: 'REF', callNumber: 'QA76.73 .L68', suffix: 'v.2' } },
            tags: { tagList: ['seminar'] } } },
        { requestRecord: {
            id: '#(titleLevelRequestId)', requestLevel: 'Title', requestType: 'Hold', status: 'Open - Not yet filled',
            requestDate: '2026-02-11T12:00:00.000+00:00', fulfillmentPreference: 'Delivery', position: 2,
            instanceId: '#(instanceId)', requesterId: '#(requesterId)',
            instance: { title: '#(instanceTitle)' },
            requester: { firstName: 'Ada', lastName: '#(requesterLastName)', barcode: '#(requesterBarcode)' } } }
      ]
      """
    * def v = call createRequest requestRows

    # 1. Query Both Requests
    * def fields = ['id', 'request_level', 'request_type', 'status', 'fulfillment_preference', 'request_date', 'request_expiration_date', 'hold_shelf_expiration_date', 'position', 'patron_comments', 'tags_tag_list', 'instance_id', 'instance_title', 'item_barcode', 'item_retrieval_service_point_name', 'requester_first_name', 'requester_middle_name', 'requester_last_name', 'requester_barcode', 'search_index_pickup_service_point_name', 'search_index_call_number_components_prefix', 'search_index_call_number_components_call_number', 'search_index_call_number_components_suffix']
    * def bothRequests = fql([cond('id', '$in', [itemLevelRequestId, titleLevelRequestId])])
    * def result = call runSyncQuery { entityTypeId: '#(requestEntityTypeId)', fqlQuery: '#(bothRequests)', fields: '#(fields)' }
    * match result.totalRecords == 2

    # 2. Check The Item-Level Request Against The Stored Values
    * def itemLevelRow = firstWhere(result.content, 'id', itemLevelRequestId)
    * match itemLevelRow contains { request_level: 'Item', request_type: 'Page', status: 'Open - Not yet filled', fulfillment_preference: 'Hold Shelf', position: 1, patron_comments: 'Needed for a seminar', instance_id: '#(instanceId)', instance_title: '#(instanceTitle)', item_barcode: '#(itemBarcode)', requester_first_name: 'Ada', requester_last_name: '#(requesterLastName)', requester_barcode: '#(requesterBarcode)', search_index_pickup_service_point_name: 'Main circulation desk' }
    * match itemLevelRow.request_date contains '2026-02-10T12:00:00'
    * match itemLevelRow.request_expiration_date contains '2026-03-10T12:00:00'
    * match itemLevelRow.hold_shelf_expiration_date contains '2026-02-20T12:00:00'
    * match itemLevelRow contains { item_retrieval_service_point_name: 'Stacks retrieval desk', requester_middle_name: 'King', search_index_call_number_components_prefix: 'REF', search_index_call_number_components_call_number: 'QA76.73 .L68', search_index_call_number_components_suffix: 'v.2' }
    * match itemLevelRow.tags_tag_list contains 'seminar'

    # 3. Compare The Item-Level Request With The Record In Request Storage
    Given path 'request-storage/requests'
    And param query = 'id==' + itemLevelRequestId
    When method GET
    Then status 200
    And match $.totalRecords == 1
    * def stored = response.requests[0]
    * match itemLevelRow contains { request_level: '#(stored.requestLevel)', request_type: '#(stored.requestType)', status: '#(stored.status)', fulfillment_preference: '#(stored.fulfillmentPreference)', position: '#(stored.position)', patron_comments: '#(stored.patronComments)', instance_title: '#(stored.instance.title)', item_barcode: '#(stored.item.barcode)', requester_barcode: '#(stored.requester.barcode)', search_index_pickup_service_point_name: '#(stored.searchIndex.pickupServicePointName)' }

    # 4. Check The Title-Level Request Without An Item
    * def titleLevelRow = firstWhere(result.content, 'id', titleLevelRequestId)
    * match titleLevelRow contains { request_level: 'Title', request_type: 'Hold', status: 'Open - Not yet filled', fulfillment_preference: 'Delivery', position: 2, instance_title: '#(instanceTitle)', item_barcode: '##null' }

    # 5. Filter By Request Level Title
    * def titleRequestsOnly = fql([cond('id', '$in', [itemLevelRequestId, titleLevelRequestId]), cond('request_level', '$eq', 'Title')])
    * def result = call runSyncQuery { entityTypeId: '#(requestEntityTypeId)', fqlQuery: '#(titleRequestsOnly)', fields: ['id', 'request_level'] }
    * match result.content[*].id == ['#(titleLevelRequestId)']

  @Positive
  Scenario: Request Fields Can Be Filtered By Type, Status, Text, Queue Position And Empty Values
    * def suffix = random_string()
    * def instanceId = call uuid
    * def holdingsId = call uuid
    * def itemId = call uuid
    * def secondItemId = call uuid
    * def requesterId = call uuid
    * def cancellationReasonId = call uuid
    * def awaitingPickupHoldId = call uuid
    * def inTransitRecallId = call uuid
    * def filledPageId = call uuid
    * def cancelledHoldId = call uuid
    * def awaitingDeliveryHoldId = call uuid

    # Prerequisites: the cancellation reason of the cancelled request (storage checks that it exists)
    Given path 'cancellation-reason-storage/cancellation-reasons'
    And request { id: '#(cancellationReasonId)', name: '#("Request filter reason " + suffix)', description: 'Cancelled at the request of the patron' }
    When method POST
    Then status 201

    # Prerequisites: five requests on one instance with different types, statuses, comments and queue positions
    # Storage needs the holdings record on item-level requests and the requester on open requests
    * def requestRows =
      """
      [
        { requestRecord: { id: '#(awaitingPickupHoldId)', requestLevel: 'Item', requestType: 'Hold', status: 'Open - Awaiting pickup', requestDate: '2026-01-15T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', position: 1, instanceId: '#(instanceId)', holdingsRecordId: '#(holdingsId)', itemId: '#(itemId)', requesterId: '#(requesterId)', patronComments: 'Rush for the final exam', item: { barcode: '#("RQA" + suffix)' } } },
        { requestRecord: { id: '#(inTransitRecallId)', requestLevel: 'Item', requestType: 'Recall', status: 'Open - In transit', requestDate: '2026-02-05T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', position: 2, instanceId: '#(instanceId)', holdingsRecordId: '#(holdingsId)', itemId: '#(itemId)', requesterId: '#(requesterId)', item: { barcode: '#("RQA" + suffix)' } } },
        { requestRecord: { id: '#(filledPageId)', requestLevel: 'Item', requestType: 'Page', status: 'Closed - Filled', requestDate: '2026-02-20T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', instanceId: '#(instanceId)', holdingsRecordId: '#(holdingsId)', itemId: '#(secondItemId)', requesterId: '#(requesterId)', item: { barcode: '#("RQB" + suffix)' } } },
        { requestRecord: { id: '#(cancelledHoldId)', requestLevel: 'Title', requestType: 'Hold', status: 'Closed - Cancelled', requestDate: '2026-03-01T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', instanceId: '#(instanceId)', requesterId: '#(requesterId)', cancellationReasonId: '#(cancellationReasonId)', cancellationAdditionalInformation: 'Patron changed plans', cancelledDate: '2026-03-02T12:00:00.000+00:00' } },
        { requestRecord: { id: '#(awaitingDeliveryHoldId)', requestLevel: 'Title', requestType: 'Hold', status: 'Open - Awaiting delivery', requestDate: '2026-03-10T12:00:00.000+00:00', fulfillmentPreference: 'Delivery', position: 3, instanceId: '#(instanceId)', requesterId: '#(requesterId)' } }
      ]
      """
    * def v = call createRequest requestRows
    * table namedRequests
      | id                     | name                     |
      | awaitingPickupHoldId   | 'Awaiting pickup hold'   |
      | inTransitRecallId      | 'In transit recall'      |
      | filledPageId           | 'Filled page'            |
      | cancelledHoldId        | 'Cancelled hold'         |
      | awaitingDeliveryHoldId | 'Awaiting delivery hold' |
    * def nameOf = function(id) { return firstWhere(namedRequests, 'id', id).name }

    # 1. Run One Query Per Filter, Each Limited To The Requests On The Instance
    * table filters
      | filter                                              | condition                                                                                    | expected                                          |
      | 'Request type is Recall'                            | cond('request_type', '$eq', 'Recall')                                                        | ['In transit recall']                             |
      | 'Status is Closed - Filled or Closed - Cancelled'   | cond('status', '$in', ['Closed - Filled', 'Closed - Cancelled'])                             | ['Filled page', 'Cancelled hold']                 |
      | 'Fulfillment preference is Delivery'                | cond('fulfillment_preference', '$eq', 'Delivery')                                            | ['Awaiting delivery hold']                        |
      | 'Request is the awaiting pickup hold'               | cond('id', '$eq', awaitingPickupHoldId)                                                      | ['Awaiting pickup hold']                          |
      | 'Patron comments contain exam'                      | cond('patron_comments', '$contains', 'exam')                                                 | ['Awaiting pickup hold']                          |
      | 'Queue position is greater than 1'                  | cond('position', '$gt', 1)                                                                   | ['In transit recall', 'Awaiting delivery hold']   |
      | 'Item barcode is empty'                             | cond('item_barcode', '$empty', true)                                                         | ['Cancelled hold', 'Awaiting delivery hold']      |
      | 'Cancellation information is Patron changed plans'  | cond('cancellation_additional_information', '$eq', 'Patron changed plans')                   | ['Cancelled hold']                                |
    * def ownRequests = cond('instance_id', '$eq', instanceId)
    * def queries = karate.map(filters, function(row) { return { entityTypeId: requestEntityTypeId, fqlQuery: fql([ownRequests, row.condition]), fields: ['id'] } })
    * def results = call runSyncQuery queries

    # 2. Check Which Requests Each Filter Returned
    * def actual = karate.map(filters, function(row, i) { return { filter: row.filter, requests: sortedNames(karate.map(results[i].content, function(r) { return nameOf(r.id) })) } })
    * def expected = karate.map(filters, function(row) { return { filter: row.filter, requests: sortedNames(row.expected) } })
    * match actual == expected

  @Positive
  Scenario: Each Type, Status, Level And Fulfillment Value Filters Exactly The Matching Requests
    * def instanceId = call uuid
    * def holdingsId = call uuid
    * def requesterId = call uuid

    # Prerequisites: eight requests on one instance, one per status, using every type, level and fulfillment preference
    # Each status is used once, so the status names the request
    * table requests
      | status                     | requestType | requestLevel | fulfillmentPreference |
      | 'Open - Not yet filled'    | 'Hold'      | 'Title'      | 'Hold Shelf'          |
      | 'Open - Awaiting pickup'   | 'Hold'      | 'Item'       | 'Hold Shelf'          |
      | 'Open - In transit'        | 'Recall'    | 'Item'       | 'Hold Shelf'          |
      | 'Open - Awaiting delivery' | 'Page'      | 'Item'       | 'Delivery'            |
      | 'Closed - Filled'          | 'Page'      | 'Item'       | 'Hold Shelf'          |
      | 'Closed - Cancelled'       | 'Recall'    | 'Title'      | 'Delivery'            |
      | 'Closed - Unfilled'        | 'Hold'      | 'Title'      | 'Hold Shelf'          |
      | 'Closed - Pickup expired'  | 'Page'      | 'Item'       | 'Hold Shelf'          |
    # Storage needs the holdings record and item on item-level requests and the requester on open requests
    * def toRequestRow = function(row) { var record = { id: uuid(), requestLevel: row.requestLevel, requestType: row.requestType, status: row.status, requestDate: '2026-02-10T12:00:00.000+00:00', fulfillmentPreference: row.fulfillmentPreference, instanceId: instanceId, requesterId: requesterId }; if (row.requestLevel == 'Item') { record.holdingsRecordId = holdingsId; record.itemId = uuid() } return { requestRecord: record } }
    * def requestRows = karate.map(requests, toRequestRow)
    * def v = call createRequest requestRows

    # 1. Run One Query Per Value, Each Limited To The Requests On The Instance
    * table valueFilters
      | column                   | property                | value                      |
      | 'status'                 | 'status'                | 'Open - Not yet filled'    |
      | 'status'                 | 'status'                | 'Open - Awaiting pickup'   |
      | 'status'                 | 'status'                | 'Open - In transit'        |
      | 'status'                 | 'status'                | 'Open - Awaiting delivery' |
      | 'status'                 | 'status'                | 'Closed - Filled'          |
      | 'status'                 | 'status'                | 'Closed - Cancelled'       |
      | 'status'                 | 'status'                | 'Closed - Unfilled'        |
      | 'status'                 | 'status'                | 'Closed - Pickup expired'  |
      | 'request_type'           | 'requestType'           | 'Hold'                     |
      | 'request_type'           | 'requestType'           | 'Recall'                   |
      | 'request_type'           | 'requestType'           | 'Page'                     |
      | 'request_level'          | 'requestLevel'          | 'Item'                     |
      | 'request_level'          | 'requestLevel'          | 'Title'                    |
      | 'fulfillment_preference' | 'fulfillmentPreference' | 'Hold Shelf'               |
      | 'fulfillment_preference' | 'fulfillmentPreference' | 'Delivery'                 |
    * def onInstance = cond('instance_id', '$eq', instanceId)
    * def queries = karate.map(valueFilters, function(row) { return { entityTypeId: requestEntityTypeId, fqlQuery: fql([onInstance, cond(row.column, '$eq', row.value)]), fields: ['id', 'status'] } })
    * def results = call runSyncQuery queries

    # 2. Check That Each Value Returns Exactly The Requests Stored With It
    * def statusesOf = function(rows) { return sortedNames(karate.map(rows, function(row) { return row.status })) }
    * def storedWith = function(property, value) { return sortedNames(karate.map(karate.filter(requests, function(request) { return request[property] == value }), function(request) { return request.status })) }
    * def actual = karate.map(valueFilters, function(row, i) { return { filter: row.column + ' = ' + row.value, requests: statusesOf(results[i].content) } })
    * def expected = karate.map(valueFilters, function(row) { return { filter: row.column + ' = ' + row.value, requests: storedWith(row.property, row.value) } })
    * match actual == expected
    # Every value is stored on at least one request, so no filter can pass by returning nothing
    * def unusedValues = karate.filter(expected, function(row) { return row.requests.length == 0 })
    * match unusedValues == []

    # 3. Filter By Status Not Equal To Closed - Cancelled
    * def notCancelled = fql([onInstance, cond('status', '$ne', 'Closed - Cancelled')])
    * def result = call runSyncQuery { entityTypeId: '#(requestEntityTypeId)', fqlQuery: '#(notCancelled)', fields: ['id', 'status'] }
    * def returnedStatuses = statusesOf(result.content)
    * def otherStatuses = sortedNames(karate.filter(karate.map(requests, function(request) { return request.status }), function(status) { return status != 'Closed - Cancelled' }))
    * match returnedStatuses == otherStatuses
    * match returnedStatuses == '#[7]'

  @Positive
  Scenario: Request, Expiration And Hold Shelf Dates Filter Correctly At Day Boundaries
    * def instanceId = call uuid
    * def requesterId = call uuid
    * def placedOctober31Id = call uuid
    * def placedNovember1Id = call uuid
    * def placedNovember30Id = call uuid

    # Prerequisites: three requests on one instance with dates at noon UTC on either side of a month boundary
    # A date-only filter value covers the whole UTC day, so each date is inside its own day and outside the next
    * table requests
      | id                 | name                 | status                   | requestDate                     | requestExpirationDate           | holdShelfExpirationDate         |
      | placedOctober31Id  | 'Placed 31 October'  | 'Open - Awaiting pickup' | '2026-10-31T12:00:00.000+00:00' | '2026-11-30T12:00:00.000+00:00' | '2026-11-10T12:00:00.000+00:00' |
      | placedNovember1Id  | 'Placed 1 November'  | 'Closed - Filled'        | '2026-11-01T12:00:00.000+00:00' | '2026-12-01T12:00:00.000+00:00' | '2026-11-11T12:00:00.000+00:00' |
      | placedNovember30Id | 'Placed 30 November' | 'Open - Not yet filled'  | '2026-11-30T12:00:00.000+00:00' |                                 |                                 |
    * def toRequestRow = function(row) { var record = { id: row.id, requestLevel: 'Title', requestType: 'Hold', status: row.status, requestDate: row.requestDate, fulfillmentPreference: 'Hold Shelf', instanceId: instanceId, requesterId: requesterId }; if (row.requestExpirationDate) record.requestExpirationDate = row.requestExpirationDate; if (row.holdShelfExpirationDate) record.holdShelfExpirationDate = row.holdShelfExpirationDate; return { requestRecord: record } }
    * def requestRows = karate.map(requests, toRequestRow)
    * def v = call createRequest requestRows
    * def nameOf = function(id) { return firstWhere(requests, 'id', id).name }

    # 1. Run One Query Per Date Filter, Each Limited To The Requests On The Instance
    * table filters
      | filter                                                    | condition                                                                                    | expected                                    |
      | 'Request date from 1 November and before 1 December'      | cond('request_date', '$gte', '2026-11-01') + ',' + cond('request_date', '$lt', '2026-12-01') | ['Placed 1 November', 'Placed 30 November'] |
      | 'Request date on or before 31 October'                    | cond('request_date', '$lte', '2026-10-31')                                                   | ['Placed 31 October']                       |
      | 'Request expiration date on or before 30 November'        | cond('request_expiration_date', '$lte', '2026-11-30')                                        | ['Placed 31 October']                       |
      | 'Request expiration date is empty'                        | cond('request_expiration_date', '$empty', true)                                              | ['Placed 30 November']                      |
      | 'Hold shelf expiration date is 10 November'               | cond('hold_shelf_expiration_date', '$eq', '2026-11-10')                                      | ['Placed 31 October']                       |
      | 'Hold shelf expiration date after 10 November'            | cond('hold_shelf_expiration_date', '$gt', '2026-11-10')                                      | ['Placed 1 November']                       |
      | 'Request date from 1 November and status Closed - Filled' | cond('request_date', '$gte', '2026-11-01') + ',' + cond('status', '$eq', 'Closed - Filled')  | ['Placed 1 November']                       |
    * def ownRequests = cond('instance_id', '$eq', instanceId)
    * def queries = karate.map(filters, function(row) { return { entityTypeId: requestEntityTypeId, fqlQuery: fql([ownRequests, row.condition]), fields: ['id'] } })
    * def results = call runSyncQuery queries

    # 2. Check Which Requests Each Filter Returned
    * def actual = karate.map(filters, function(row, i) { return { filter: row.filter, requests: sortedNames(karate.map(results[i].content, function(r) { return nameOf(r.id) })) } })
    * def expected = karate.map(filters, function(row) { return { filter: row.filter, requests: sortedNames(row.expected) } })
    * match actual == expected

  @Positive
  Scenario: Requests Are Found By Pickup And Retrieval Service Point, Including Open Pages For One Retrieval Desk
    * def suffix = random_string()
    * def instanceId = call uuid
    * def holdingsId = call uuid
    * def requesterId = call uuid
    * def deskA = 'Request desk A ' + suffix
    * def deskB = 'Request desk B ' + suffix
    * def openPageAToBId = call uuid
    * def openPageBToAId = call uuid
    * def openHoldAToAId = call uuid
    * def cancelledPageAToBId = call uuid

    # Prerequisites: four item-level requests on one instance, each with the desk the item is retrieved at and the desk it is picked up at
    * table requests
      | id                  | name                    | requestType | status                  | retrieval | pickup |
      | openPageAToBId      | 'Open page A to B'      | 'Page'      | 'Open - Not yet filled' | deskA     | deskB  |
      | openPageBToAId      | 'Open page B to A'      | 'Page'      | 'Open - Not yet filled' | deskB     | deskA  |
      | openHoldAToAId      | 'Open hold A to A'      | 'Hold'      | 'Open - Not yet filled' | deskA     | deskA  |
      | cancelledPageAToBId | 'Cancelled page A to B' | 'Page'      | 'Closed - Cancelled'    | deskA     | deskB  |
    * def toRequestRow = function(row) { return { requestRecord: { id: row.id, requestLevel: 'Item', requestType: row.requestType, status: row.status, requestDate: '2026-02-10T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', instanceId: instanceId, holdingsRecordId: holdingsId, itemId: uuid(), requesterId: requesterId, item: { retrievalServicePointName: row.retrieval }, searchIndex: { pickupServicePointName: row.pickup } } } }
    * def requestRows = karate.map(requests, toRequestRow)
    * def v = call createRequest requestRows
    * def nameOf = function(id) { return firstWhere(requests, 'id', id).name }

    # 1. Run One Query Per Service Point Filter, Each Limited To The Requests On The Instance
    # The last filter is the open pages to pull at one retrieval desk, a use case of UXPROD-5164
    * table filters
      | filter                              | condition                                                                                                                                                 | expected                                                          |
      | 'Pickup service point is desk B'    | cond('search_index_pickup_service_point_name', '$eq', deskB)                                                                                              | ['Open page A to B', 'Cancelled page A to B']                     |
      | 'Retrieval service point is desk A' | cond('item_retrieval_service_point_name', '$eq', deskA)                                                                                                   | ['Open page A to B', 'Open hold A to A', 'Cancelled page A to B'] |
      | 'Open pages to retrieve at desk A'  | cond('request_type', '$eq', 'Page') + ',' + cond('status', '$eq', 'Open - Not yet filled') + ',' + cond('item_retrieval_service_point_name', '$eq', deskA) | ['Open page A to B']                                              |
    * def ownRequests = cond('instance_id', '$eq', instanceId)
    * def queries = karate.map(filters, function(row) { return { entityTypeId: requestEntityTypeId, fqlQuery: fql([ownRequests, row.condition]), fields: ['id'] } })
    * def results = call runSyncQuery queries

    # 2. Check Which Requests Each Filter Returned
    * def actual = karate.map(filters, function(row, i) { return { filter: row.filter, requests: sortedNames(karate.map(results[i].content, function(r) { return nameOf(r.id) })) } })
    * def expected = karate.map(filters, function(row) { return { filter: row.filter, requests: sortedNames(row.expected) } })
    * match actual == expected

  @Positive
  Scenario: Proxy And Direct Requests Are Both Returned With Proxy Fields Only On The Proxy Request
    * def suffix = random_string()
    * def instanceId = call uuid
    * def requesterId = call uuid
    * def proxyUserId = call uuid
    * def proxyRequestId = call uuid
    * def directRequestId = call uuid
    * def requesterBarcode = 'RQDIRECT' + suffix
    * def proxyBarcode = 'RQPROXY' + suffix
    * def proxyLastName = 'Proxy ' + suffix

    # Prerequisites: two requests by one patron on one instance, one of them placed through a proxy
    * def requester = { firstName: 'Petra', lastName: '#("Patron " + suffix)', barcode: '#(requesterBarcode)' }
    * def requestRows =
      """
      [
        { requestRecord: { id: '#(proxyRequestId)', requestLevel: 'Title', requestType: 'Hold', status: 'Open - Not yet filled', requestDate: '2026-02-10T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', instanceId: '#(instanceId)', requesterId: '#(requesterId)', requester: '#(requester)', proxyUserId: '#(proxyUserId)', proxy: { firstName: 'Pat', lastName: '#(proxyLastName)', barcode: '#(proxyBarcode)' } } },
        { requestRecord: { id: '#(directRequestId)', requestLevel: 'Title', requestType: 'Hold', status: 'Open - Not yet filled', requestDate: '2026-02-10T13:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', instanceId: '#(instanceId)', requesterId: '#(requesterId)', requester: '#(requester)' } }
      ]
      """
    * def v = call createRequest requestRows
    * def fields = ['id', 'requester_barcode', 'proxy_first_name', 'proxy_last_name', 'proxy_barcode']
    * def onInstance = cond('instance_id', '$eq', instanceId)

    # 1. Query Both Requests
    * def result = call runSyncQuery { entityTypeId: '#(requestEntityTypeId)', fqlQuery: '#(fql([onInstance]))', fields: '#(fields)' }
    * match result.totalRecords == 2

    # 2. Check That Only The Proxy Request Has Proxy Data
    * def proxyRow = firstWhere(result.content, 'id', proxyRequestId)
    * def directRow = firstWhere(result.content, 'id', directRequestId)
    * match proxyRow contains { requester_barcode: '#(requesterBarcode)', proxy_first_name: 'Pat', proxy_last_name: '#(proxyLastName)', proxy_barcode: '#(proxyBarcode)' }
    * match directRow contains { requester_barcode: '#(requesterBarcode)', proxy_first_name: '##null', proxy_last_name: '##null', proxy_barcode: '##null' }

    # 3. Filter By The Proxy Barcode
    * def byProxyBarcode = fql([onInstance, cond('proxy_barcode', '$eq', proxyBarcode)])
    * def result = call runSyncQuery { entityTypeId: '#(requestEntityTypeId)', fqlQuery: '#(byProxyBarcode)', fields: '#(fields)' }
    * match result.content[*].id == ['#(proxyRequestId)']

    # 4. Filter By An Empty Proxy Barcode
    * def withoutProxy = fql([onInstance, cond('proxy_barcode', '$empty', true)])
    * def result = call runSyncQuery { entityTypeId: '#(requestEntityTypeId)', fqlQuery: '#(withoutProxy)', fields: '#(fields)' }
    * match result.content[*].id == ['#(directRequestId)']

  @Negative
  Scenario: Deprecated Patron Group Snapshot Stored On A Request Is Never Returned
    * def suffix = random_string()
    * def requestId = call uuid
    * def instanceId = call uuid
    * def requesterId = call uuid
    * def proxyUserId = call uuid
    * def snapshotGroup = 'Snapshot group ' + suffix
    * def proxySnapshotGroup = 'Proxy snapshot group ' + suffix
    * def requesterBarcode = 'RQSNAP' + suffix
    * def proxyBarcode = 'RQPROXY' + suffix

    # Prerequisites: a proxy request whose stored requester and proxy snapshots still carry the deprecated patron group
    * def requestRecord =
      """
      {
        id: '#(requestId)', requestLevel: 'Title', requestType: 'Hold', status: 'Open - Not yet filled',
        requestDate: '2026-02-10T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf',
        instanceId: '#(instanceId)', requesterId: '#(requesterId)', proxyUserId: '#(proxyUserId)',
        requester: { firstName: 'Grace', lastName: '#("Hopper " + suffix)', barcode: '#(requesterBarcode)', patronGroup: '#(snapshotGroup)' },
        proxy: { firstName: 'Alan', lastName: '#("Turing " + suffix)', barcode: '#(proxyBarcode)', patronGroup: '#(proxySnapshotGroup)' }
      }
      """
    * def v = call createRequest { requestRecord: '#(requestRecord)' }

    # 1. Try To Filter By The Requester Patron Group Snapshot
    * def requesterGroupFilter = fql([cond('requester_patron_group', '$eq', snapshotGroup)])
    Given path 'query'
    And request { entityTypeId: '#(requestEntityTypeId)', fqlQuery: '#(requesterGroupFilter)' }
    When method POST
    Then status 400
    And match $.parameters[*].key contains 'requester_patron_group'
    And match $.parameters[*].value contains 'Field requester_patron_group is not present in definition of entity type mod_circulation_storage__request'

    # 2. Try To Filter By The Proxy Patron Group Snapshot
    * def proxyGroupFilter = fql([cond('proxy_patron_group', '$eq', proxySnapshotGroup)])
    Given path 'query'
    And request { entityTypeId: '#(requestEntityTypeId)', fqlQuery: '#(proxyGroupFilter)' }
    When method POST
    Then status 400
    And match $.parameters[*].key contains 'proxy_patron_group'

    # 3. Query The Request With Every Field Offered To Users
    Given path 'entity-types', requestEntityTypeId
    When method GET
    Then status 200
    * def offeredFields = karate.map(response.columns, function(column) { return column.name })
    * def thisRequest = fql([cond('id', '$eq', requestId)])
    * def result = call runSyncQuery { entityTypeId: '#(requestEntityTypeId)', fqlQuery: '#(thisRequest)', fields: '#(offeredFields)' }
    * match result.totalRecords == 1
    * match result.content[0] contains { requester_barcode: '#(requesterBarcode)', proxy_barcode: '#(proxyBarcode)' }
    * string returnedRequest = result.content[0]
    * match returnedRequest !contains snapshotGroup
    * match returnedRequest !contains proxySnapshotGroup

  # Ignored until the open question on CIRCSTORE-687 is answered: FQL validation only checks that a field exists
  # (FqlValidationService) and queries run with hidden fields included, so the hidden raw record can be filtered on today
  @ignore
  @Negative
  Scenario: Raw Request Record Cannot Be Used To Find The Deprecated Patron Group Snapshot
    * def suffix = random_string()
    * def requestId = call uuid
    * def snapshotGroup = 'Raw snapshot group ' + suffix

    # Prerequisites: a request whose stored requester snapshot still carries the deprecated patron group
    * def requestRecord =
      """
      {
        id: '#(requestId)', requestLevel: 'Title', requestType: 'Hold', status: 'Open - Not yet filled',
        requestDate: '2026-02-10T12:00:00.000+00:00', fulfillmentPreference: 'Hold Shelf', instanceId: '#(uuid())', requesterId: '#(uuid())',
        requester: { firstName: 'Grace', lastName: '#("Hopper " + suffix)', barcode: '#("RQRAW" + suffix)', patronGroup: '#(snapshotGroup)' }
      }
      """
    * def v = call createRequest { requestRecord: '#(requestRecord)' }

    # 1. Try To Filter The Raw Request Record By The Snapshot Patron Group
    * def rawRecordFilter = fql([cond('jsonb', '$contains', snapshotGroup)])
    Given path 'query'
    And request { entityTypeId: '#(requestEntityTypeId)', fqlQuery: '#(rawRecordFilter)' }
    When method POST
    Then status 400
