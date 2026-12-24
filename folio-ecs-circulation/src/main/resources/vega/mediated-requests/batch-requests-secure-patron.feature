@parallel=false
Feature: Mediated batch request for a secure patron who has another request awaiting fulfilment

  Background:
    * url baseUrl
    * configure readTimeout = 600000
    * callonce login admin
    * callonce read('classpath:vega/mediated-requests/mediated-requests-variables.feature')
    * callonce read('classpath:vega/common/mediated-requests-consortium-setup.feature')

    * def eurekaLogin = read('classpath:common-consortia/eureka/initData.feature@Login')
    * def createPatronUser = read('classpath:vega/mediated-requests/mediated-requests-init-data.feature@CreatePatronUser')
    * def createInventory = read('classpath:vega/mediated-requests/mediated-requests-init-data.feature@CreateSharedInstanceWithItemInCollege')
    * def createItem = read('classpath:vega/mediated-requests/batch-requests-helpers.feature@CreateItem')
    * def editAndConfirm = read('classpath:vega/mediated-requests/batch-requests-helpers.feature@EditAndConfirmMediatedRequest')

    * def centralLogin = call eurekaLogin { username: '#(consortiaAdmin.username)', password: '#(consortiaAdmin.password)', tenant: '#(centralTenant)' }
    * def centralOkapitoken = centralLogin.okapitoken
    * def uniLogin = call eurekaLogin { username: '#(universityUser1.username)', password: '#(universityUser1.password)', tenant: '#(universityTenant)' }
    * def uniOkapitoken = uniLogin.okapitoken
    * def collegeLogin = call eurekaLogin { username: '#(collegeUser1.username)', password: '#(collegeUser1.password)', tenant: '#(collegeTenant)' }
    * def collegeOkapitoken = collegeLogin.okapitoken
    * def headersCentral = { 'Content-Type': 'application/json', 'Accept': 'application/json', 'x-okapi-token': '#(centralOkapitoken)', 'x-okapi-tenant': '#(centralTenant)' }
    * def headersUniversity = { 'Content-Type': 'application/json', 'Accept': 'application/json', 'x-okapi-token': '#(uniOkapitoken)', 'x-okapi-tenant': '#(universityTenant)' }
    * def headersCollege = { 'Content-Type': 'application/json', 'Accept': 'application/json', 'x-okapi-token': '#(collegeOkapitoken)', 'x-okapi-tenant': '#(collegeTenant)' }

  @C1474739
  Scenario: patron account lists the batch while the patron has another request in 'Open - Awaiting delivery'
    # ========== Preconditions 1-2, 6-7: TLR settings, policies, service points ==========
    # Provided by mediated-requests-consortium-setup.feature.

    # ========== Preconditions 3-4: shared instance with three items on a college holding ==========
    # Items #1 and #2 go into the batch. Item #3 is the helper's item and gets the delivery request.
    * def inv = call createInventory { instanceTitle: 'FAT-28963 Secure Patron Batch Request' }
    * def inventory = inv.inventory
    * def batchItem1Id = uuid()
    * def batchItem2Id = uuid()
    * table batchItems
      | itemId       |
      | batchItem1Id |
      | batchItem2Id |
    * call createItem batchItems
    * def batchItemIds = karate.jsonPath(batchItems, '$[*].itemId')

    # Both the batch and the confirmation look the items up in the shared search index.
    # The instance can be indexed before its items, so a missing 'items' means "not yet".
    * def allItemsIndexed =
      """
      function(body) {
        if (!body || body.totalRecords != 1 || !body.instances[0].items) return false;
        var ids = karate.map(body.instances[0].items, function(i) { return i.id });
        return ids.indexOf(inventory.itemId) != -1 && ids.indexOf(batchItem1Id) != -1 && ids.indexOf(batchItem2Id) != -1;
      }
      """
    * configure headers = headersCentral
    * configure retry = { count: 40, interval: 15000 }
    Given path 'search/instances'
    And param query = 'id=="' + inventory.instanceId + '"'
    And param expandAll = true
    And retry until responseStatus == 200 && allItemsIndexed(response)
    When method GET
    Then status 200

    # ========== Precondition 5: secure patron ==========
    # The patron's home tenant defaults to the secure (university) tenant.
    * def patron = call createPatronUser

    # ========== Precondition 9: multi-item requesting enabled ==========
    # mod-patron reads this setting only in the tenant that serves /patron/account, the secure one.
    * configure headers = headersUniversity
    Given path 'patron/settings'
    And request { scope: 'mod-patron', key: 'isMultiItemRequestingFeatureEnabled', value: { enabled: true } }
    When method POST
    Then status 201
    Given path 'patron/settings'
    And param query = 'key==isMultiItemRequestingFeatureEnabled'
    When method GET
    Then status 200
    And match response.settings == '#[1]'
    And match response.settings[0].value.enabled == true

    # ========== Precondition 10: create and confirm a delivery mediated request for item #3 ==========
    Given path 'requests-mediated/mediated-requests'
    And request
      """
      {
        "requestType": "Page",
        "fulfillmentPreference": "Delivery",
        "requestLevel": "Item",
        "requestDate": "#(java.time.Instant.now().toString())",
        "instanceId": "#(inventory.instanceId)",
        "holdingsRecordId": "#(inventory.holdingId)",
        "itemId": "#(inventory.itemId)",
        "item": { "barcode": "#(inventory.itemBarcode)" },
        "requesterId": "#(patron.requesterId)"
      }
      """
    When method POST
    Then status 201
    And match response.status == 'New - Awaiting confirmation'
    And match response.fulfillmentPreference == 'Delivery'
    * def deliveryMediatedRequestId = response.id

    * configure retry = { count: 10, interval: 15000 }
    Given path 'requests-mediated/mediated-requests', deliveryMediatedRequestId, 'confirm'
    And retry until responseStatus == 204
    When method POST
    Then status 204

    Given path 'requests-mediated/mediated-requests', deliveryMediatedRequestId
    When method GET
    Then status 200
    And match response.status == 'Open - Not yet filled'
    And match response.confirmedRequestId == '#uuid'
    * def deliveryRequestId = response.confirmedRequestId

    # ========== Precondition 11: check in item #3 in the member tenant ==========
    * configure headers = headersCollege
    Given path 'circulation/check-in-by-barcode'
    And request { itemBarcode: '#(inventory.itemBarcode)', servicePointId: '#(mrCollegeServicePointId)', checkInDate: '#(java.time.Instant.now().toString())' }
    When method POST
    Then status 200

    * configure headers = headersUniversity
    * configure retry = { count: 20, interval: 15000 }
    Given path 'requests-mediated/mediated-requests', deliveryMediatedRequestId
    And retry until responseStatus == 200 && response.status == 'Open - In transit for approval'
    When method GET
    Then status 200

    # ========== Precondition 12: confirm item #3 arrival in the secure tenant ==========
    Given path 'requests-mediated/confirm-item-arrival'
    And request { itemBarcode: '#(inventory.itemBarcode)' }
    When method POST
    Then status 200
    Given path 'requests-mediated/mediated-requests', deliveryMediatedRequestId
    When method GET
    Then status 200
    And match response.status == 'Open - Item arrived'

    # ========== Precondition 13: send item #3 in transit in the secure tenant ==========
    Given path 'requests-mediated/send-item-in-transit'
    And request { itemBarcode: '#(inventory.itemBarcode)' }
    When method POST
    Then status 200
    Given path 'requests-mediated/mediated-requests', deliveryMediatedRequestId
    When method GET
    Then status 200
    And match response.status == 'Open - In transit to be checked out'

    # ========== Precondition 14: check in item #3 in the secure tenant, no checkout ==========
    # Arrival confirmation restored the request's 'Delivery' preference, so check-in at any
    # service point leaves it awaiting delivery.
    Given path 'circulation/check-in-by-barcode'
    And request { itemBarcode: '#(inventory.itemBarcode)', servicePointId: '#(mrCentralServicePointId)', checkInDate: '#(java.time.Instant.now().toString())' }
    When method POST
    Then status 200

    Given path 'request-storage/requests', deliveryRequestId
    And retry until responseStatus == 200 && response.status == 'Open - Awaiting delivery'
    When method GET
    Then status 200
    And match response.fulfillmentPreference == 'Delivery'

    # This status is the trigger for MCBFF-206.
    Given path 'requests-mediated/mediated-requests', deliveryMediatedRequestId
    And retry until responseStatus == 200 && response.status == 'Open - Awaiting delivery'
    When method GET
    Then status 200

    # ========== Step 1: submit a mediated batch request for items #1 and #2 in the secure tenant ==========
    * def patronComments = 'FAT-28963 secure patron batch request'
    * table itemRequests
      | itemId       | pickupServicePointId    |
      | batchItem1Id | mrCentralServicePointId |
      | batchItem2Id | mrCentralServicePointId |
    Given path 'requests-mediated/batch-mediated-requests'
    And request { requesterId: '#(patron.requesterId)', patronComments: '#(patronComments)', mediatedWorkflow: 'Multi-Item request', itemRequests: '#(itemRequests)' }
    When method POST
    Then status 201
    And match response contains { batchId: '#uuid', requesterId: '#(patron.requesterId)', patronComments: '#(patronComments)', mediatedWorkflow: 'Multi-Item request', mediatedRequestStatus: 'Pending' }
    * def batchId = response.batchId

    # ========== Step 2: confirm the mediated requests created by the batch ==========
    * configure retry = { count: 40, interval: 15000 }
    Given path 'requests-mediated/batch-mediated-requests', batchId
    And retry until responseStatus == 200 && (response.mediatedRequestStatus == 'Completed' || response.mediatedRequestStatus == 'Failed')
    When method GET
    Then status 200
    And match response.mediatedRequestStatus == 'Completed'

    Given path 'requests-mediated/batch-mediated-requests', batchId, 'details'
    And param limit = 100
    When method GET
    Then status 200
    And match response.totalRecords == 2
    And match each response.mediatedBatchRequestDetails contains { batchId: '#(batchId)', requesterId: '#(patron.requesterId)', mediatedRequestStatus: 'Completed', confirmedRequestId: '#uuid' }
    And match response.mediatedBatchRequestDetails[*].itemId contains only batchItemIds

    # In the secure tenant, confirmedRequestId of a batch detail is the mediated request's id.
    # Items created by @CreateItem use their id as the barcode.
    * def toConfirm = karate.map(response.mediatedBatchRequestDetails, function(d) { return { mediatedRequestId: d.confirmedRequestId, itemId: d.itemId, itemBarcode: d.itemId, pickupServicePointId: d.pickupServicePointId } })
    * call editAndConfirm toConfirm

    # ========== Step 3: the patron account reports the batch ==========
    * configure headers = headersUniversity
    Given path 'patron/account', patron.requesterId
    And param includeBatches = true
    When method GET
    Then status 200
    And match response.totalLoans == 0
    And match response.totalChargesCount == 0
    # Open requests: the delivery request for item #3 and the two confirmed batch requests.
    And match response.totalHolds == 3
    And match response.batches == '#[1]'
    And match response.batches[0] contains { batchRequestId: '#(batchId)', status: 'Completed', itemsTotal: 2, itemsRequested: 2, itemsPending: 0, itemsFailed: 0 }
    And match response.batches[0].itemsRequestedDetails[*].itemId contains only batchItemIds
