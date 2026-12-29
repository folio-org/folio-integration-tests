# FAT-21604, Create Karate tests for ILR and TLR ECS requests via mod-circulation-bff
# FAT-28991, https://foliotest.testrail.io/index.php?/cases/view/1528160
@parallel=false
Feature: ECS ILR and TLR requests creation via mod-circulation-bff

  Background:
    * url baseUrl
    * configure readTimeout = 600000
    * callonce login admin

    # Fixed UUIDs for inventory entities shared across scenarios
    * callonce read('classpath:vega/ecs-requests/ecs-requests-variables.feature')

    # Run common consortium setup (tenants, inventory, policies, ECS TLR)
    * callonce read('classpath:vega/common/ecs-consortium-setup.feature')

    * def eurekaLogin = read('classpath:common-consortia/eureka/initData.feature@Login')
    * def setupInventory = read('classpath:vega/ecs-requests/ecs-inventory-setup.feature@CreateItemForSharedInstanceInUniversity')

  Scenario: create ILR ECS request via mod-circulation-bff
    * def centralLogin = call eurekaLogin { username: '#(consortiaAdmin.username)', password: '#(consortiaAdmin.password)', tenant: '#(centralTenant)' }
    * def okapitoken = centralLogin.okapitoken
    * def headersCentral = { 'Content-Type': 'application/json', 'Accept': 'application/json', 'x-okapi-token': '#(okapitoken)', 'x-okapi-tenant': '#(centralTenant)' }

    # Create user group and patron user in central tenant
    * configure headers = headersCentral
    * def groupId = uuid()
    Given path 'groups'
    And request { id: '#(groupId)', group: '#("ecs-ilr-grp-" + randomMillis())', desc: 'ECS ILR test group', expirationOffsetInDays: '60' }
    When method POST
    Then status 201

    * def userId = uuid()
    * def userBarcode = 'ECS-ILR-' + randomMillis()
    Given path 'users'
    And request
      """
      {
        "id": "#(userId)",
        "username": "#(userBarcode)",
        "barcode": "#(userBarcode)",
        "active": true,
        "type": "patron",
        "patronGroup": "#(groupId)",
        "personal": { "lastName": "ECSTest", "firstName": "ILRUser", "email": "ecs-ilr@test.com", "preferredContactTypeId": "002", "addresses": [] },
        "departments": [],
        "expirationDate": "2028-12-31T23:59:59.000+00:00"
      }
      """
    When method POST
    Then status 201

    Given path 'users', userId
    When method GET
    Then status 200
    * def requester = response

    # Create inventory in university tenant and share instance to central
    * def universityLogin = call eurekaLogin { username: '#(universityUser1.username)', password: '#(universityUser1.password)', tenant: '#(universityTenant)' }
    * def inventoryParams = { okapitoken: '#(okapitoken)', centralTenant: '#(centralTenant)', consortiumId: '#(consortiumId)', uniOkapitoken: '#(universityLogin.okapitoken)', universityTenant: '#(universityTenant)', instanceTypeId: '#(uniInstanceTypeId)', locationId: '#(uniLocationId)', holdingsSourceId: '#(uniHoldingsSourceId)', materialTypeId: '#(uniMaterialTypeId)', loanTypeId: '#(uniLoanTypeId)', instanceTitle: 'ECS ILR Test Instance' }
    * def inventory = call setupInventory inventoryParams

    # Wait until item is visible via allowed-service-points (confirms mod-search indexing)
    * configure headers = headersCentral
    * configure retry = { count: 40, interval: 15000 }
    Given path 'circulation-bff/requests/allowed-service-points'
    And param requesterId = userId
    And param operation = 'create'
    And param itemId = inventory.itemId
    And retry until responseStatus == 200 && response && karate.sizeOf(response) > 0
    When method GET
    Then status 200
    * def allowedSpIds = response.Page ? response.Page.map(function(sp){ return sp.id }) : []
    * if (!allowedSpIds.includes(ecsServicePointId)) karate.fail('ILR: ecsServicePointId not found in allowed service points: ' + karate.toJson(response))

    # Create ILR ECS request via mod-circulation-bff
    Given path 'circulation-bff/requests'
    And headers { 'Content-Type': 'application/json', 'Accept': 'application/json', 'x-okapi-token': '#(okapitoken)', 'x-okapi-tenant': '#(centralTenant)', 'x-okapi-consortium-tenant': 'true', 'x-consortium-id': '#(consortiumId)' }
    And request
      """
      {
        "id": "#(uuid())",
        "requestType": "Page",
        "requestLevel": "Item",
        "requestDate": "#(java.time.Instant.now().toString())",
        "fulfillmentPreference": "Hold Shelf",
        "instanceId": "#(inventory.instanceId)",
        "holdingsRecordId": "#(inventory.holdingId)",
        "itemId": "#(inventory.itemId)",
        "item": { "barcode": "#(inventory.itemBarcode)" },
        "requesterId": "#(userId)",
        "requester": "#(requester)",
        "pickupServicePointId": "#(ecsServicePointId)"
      }
      """
    When method POST
    Then status 201
    And match response.requestLevel == 'Item'
    And match response.itemId == inventory.itemId
    And match response.instanceId == inventory.instanceId
    And match response.requesterId == userId
    And match response.pickupServicePointId == ecsServicePointId
    And match response.status == 'Open - Not yet filled'

  Scenario: create TLR ECS request via mod-circulation-bff
    * def centralLogin = call eurekaLogin { username: '#(consortiaAdmin.username)', password: '#(consortiaAdmin.password)', tenant: '#(centralTenant)' }
    * def okapitoken = centralLogin.okapitoken
    * def headersCentral = { 'Content-Type': 'application/json', 'Accept': 'application/json', 'x-okapi-token': '#(okapitoken)', 'x-okapi-tenant': '#(centralTenant)' }

    # Create user group and patron user in central tenant
    * configure headers = headersCentral
    * def groupId = uuid()
    Given path 'groups'
    And request { id: '#(groupId)', group: '#("ecs-tlr-grp-" + randomMillis())', desc: 'ECS TLR test group', expirationOffsetInDays: '60' }
    When method POST
    Then status 201

    * def userId = uuid()
    * def userBarcode = 'ECS-TLR-' + randomMillis()
    Given path 'users'
    And request
      """
      {
        "id": "#(userId)",
        "username": "#(userBarcode)",
        "barcode": "#(userBarcode)",
        "active": true,
        "type": "patron",
        "patronGroup": "#(groupId)",
        "personal": { "lastName": "ECSTest", "firstName": "TLRUser", "email": "ecs-tlr@test.com", "preferredContactTypeId": "002", "addresses": [] },
        "departments": [],
        "expirationDate": "2028-12-31T23:59:59.000+00:00"
      }
      """
    When method POST
    Then status 201

    Given path 'users', userId
    When method GET
    Then status 200
    * def requester = response

    # Create instance in central tenant, share to university (sync), create holding+item in university
    * def universityLogin = call eurekaLogin { username: '#(universityUser1.username)', password: '#(universityUser1.password)', tenant: '#(universityTenant)' }
    * def inventoryParams = { okapitoken: '#(okapitoken)', centralTenant: '#(centralTenant)', consortiumId: '#(consortiumId)', uniOkapitoken: '#(universityLogin.okapitoken)', universityTenant: '#(universityTenant)', instanceTypeId: '#(uniInstanceTypeId)', locationId: '#(uniLocationId)', holdingsSourceId: '#(uniHoldingsSourceId)', materialTypeId: '#(uniMaterialTypeId)', loanTypeId: '#(uniLoanTypeId)', instanceTitle: 'ECS TLR Test Instance' }
    * def inventory = call setupInventory inventoryParams

    # Wait until instance is indexed by mod-search (confirms cross-tenant visibility)
    * configure headers = headersCentral
    * configure retry = { count: 40, interval: 15000 }
    Given path 'circulation-bff/requests/allowed-service-points'
    And param requesterId = userId
    And param operation = 'create'
    And param instanceId = inventory.instanceId
    And retry until responseStatus == 200 && response && karate.sizeOf(response) > 0
    When method GET
    Then status 200
    * def allowedSpIds = response.Page ? response.Page.map(function(sp){ return sp.id }) : []
    * if (!allowedSpIds.includes(ecsServicePointId)) karate.fail('TLR: ecsServicePointId not found in allowed service points: ' + karate.toJson(response))

    # Create TLR ECS request via mod-circulation-bff
    Given path 'circulation-bff/requests'
    And headers { 'Content-Type': 'application/json', 'Accept': 'application/json', 'x-okapi-token': '#(okapitoken)', 'x-okapi-tenant': '#(centralTenant)', 'x-okapi-consortium-tenant': 'true', 'x-consortium-id': '#(consortiumId)' }
    And request
      """
      {
        "id": "#(uuid())",
        "requestType": "Page",
        "requestLevel": "Title",
        "requestDate": "#(java.time.Instant.now().toString())",
        "fulfillmentPreference": "Hold Shelf",
        "instanceId": "#(inventory.instanceId)",
        "requesterId": "#(userId)",
        "requester": "#(requester)",
        "pickupServicePointId": "#(ecsServicePointId)"
      }
      """
    When method POST
    Then status 201
    And match response.requestLevel == 'Title'
    And match response.instanceId == inventory.instanceId
    And match response.requesterId == userId
    And match response.pickupServicePointId == ecsServicePointId
    And match response.status == 'Open - Not yet filled'

  # Renew-by-barcode OVERRIDE validation errors on a NON-renewable loan created via an ECS item-level request.
  # The member tenant of the ECS suites is the university tenant (see ecs-requests-variables.feature).
  # In the central tenant the Check out app goes through mod-circulation-bff, which hands ECS check-outs to mod-tlr:
  # mod-tlr dry-runs the check-out in the item's tenant, copies the loan policy found there into the central tenant and
  # forces it on the loan. That is how "the loan policy from the member tenant" applies; the scenario asserts it.
  # On renewal, mod-circulation reuses the loan's own policy only for a recognised ECS loan (ECS_TLR_FEATURE_ENABLED=true);
  # otherwise it resolves the policy from the central rules. The central tenant therefore gets a non-renewable rule for
  # the patron's group as well, as C1528161 does for the secure tenant.
  @C1528160
  Scenario: renew-by-barcode override validation errors on a non-renewable loan created via ECS item-level request
    * def createPatronUser = read('classpath:vega/mediated-requests/mediated-requests-init-data.feature@CreatePatronUser')
    * def ensureNonRenewableRule = read('classpath:vega/mediated-requests/mediated-requests-init-data.feature@EnsureNonRenewableGroupRule')

    * def centralLogin = call eurekaLogin { username: '#(consortiaAdmin.username)', password: '#(consortiaAdmin.password)', tenant: '#(centralTenant)' }
    * def centralOkapitoken = centralLogin.okapitoken
    * def universityLogin = call eurekaLogin { username: '#(universityUser1.username)', password: '#(universityUser1.password)', tenant: '#(universityTenant)' }
    * def uniOkapitoken = universityLogin.okapitoken
    * def collegeLogin = call eurekaLogin { username: '#(collegeUser1.username)', password: '#(collegeUser1.password)', tenant: '#(collegeTenant)' }
    * def collegeOkapitoken = collegeLogin.okapitoken
    * def headersCentral = { 'Content-Type': 'application/json', 'Accept': 'application/json', 'x-okapi-token': '#(centralOkapitoken)', 'x-okapi-tenant': '#(centralTenant)' }
    * def headersUniversity = { 'Content-Type': 'application/json', 'Accept': 'application/json', 'x-okapi-token': '#(uniOkapitoken)', 'x-okapi-tenant': '#(universityTenant)' }

    # Prerequisites: shared instance with one holding and an available item in the member tenant
    * def inventoryParams = { okapitoken: '#(centralOkapitoken)', centralTenant: '#(centralTenant)', consortiumId: '#(consortiumId)', uniOkapitoken: '#(uniOkapitoken)', universityTenant: '#(universityTenant)', instanceTypeId: '#(uniInstanceTypeId)', locationId: '#(uniLocationId)', holdingsSourceId: '#(uniHoldingsSourceId)', materialTypeId: '#(uniMaterialTypeId)', loanTypeId: '#(uniLoanTypeId)', instanceTitle: 'ECS Renewal Override Errors Non-Renewable' }
    * def inventory = call setupInventory inventoryParams

    # Prerequisites: patron with a barcode in the central tenant (its patron group is also created in the member tenants)
    * def patron = call createPatronUser { uniOkapitoken: '#(uniOkapitoken)', universityTenant: '#(universityTenant)', collegeOkapitoken: '#(collegeOkapitoken)', collegeTenant: '#(collegeTenant)', centralOkapitoken: '#(centralOkapitoken)', centralTenant: '#(centralTenant)', patronTenant: '#(centralTenant)', patronOkapitoken: '#(centralOkapitoken)' }
    * configure headers = headersCentral
    Given path 'users', patron.requesterId
    When method GET
    Then status 200
    * def requester = response

    # The case's title level request settings (central, member, consortium) are enabled by ecs-consortium-setup.feature

    # Prerequisites: ECS item-level Page request for the patron in the central tenant; the pickup service point is ecsServicePointId
    # mod-search readiness gate: wait until the item and the pickup service point are offered to the patron
    * def offersPageAt = function(r, servicePointId) { return r.Page != null && r.Page.map(function(sp) { return sp.id }).indexOf(servicePointId) > -1 }
    * configure retry = { count: 40, interval: 15000 }
    Given path 'circulation-bff/requests/allowed-service-points'
    And param requesterId = patron.requesterId
    And param operation = 'create'
    And param itemId = inventory.itemId
    And retry until responseStatus == 200 && offersPageAt(response, ecsServicePointId)
    When method GET
    Then status 200

    Given path 'circulation-bff/requests'
    And headers { 'Content-Type': 'application/json', 'Accept': 'application/json', 'x-okapi-token': '#(centralOkapitoken)', 'x-okapi-tenant': '#(centralTenant)', 'x-okapi-consortium-tenant': 'true', 'x-consortium-id': '#(consortiumId)' }
    And request
      """
      {
        "id": "#(uuid())",
        "requestType": "Page",
        "requestLevel": "Item",
        "requestDate": "#(java.time.Instant.now().toString())",
        "fulfillmentPreference": "Hold Shelf",
        "instanceId": "#(inventory.instanceId)",
        "holdingsRecordId": "#(inventory.holdingId)",
        "itemId": "#(inventory.itemId)",
        "item": { "barcode": "#(inventory.itemBarcode)" },
        "requesterId": "#(patron.requesterId)",
        "requester": "#(requester)",
        "pickupServicePointId": "#(ecsServicePointId)"
      }
      """
    When method POST
    Then status 201
    And match response.requestLevel == 'Item'
    And match response.itemId == inventory.itemId
    And match response.requesterId == patron.requesterId
    And match response.pickupServicePointId == ecsServicePointId
    And match response.status == 'Open - Not yet filled'
    # mod-circulation-bff returns the primary request of the central tenant
    * def ecsRequestId = response.id

    # Prerequisites: the member tenant's loan policy that applies to this patron does not allow renewals
    * def memberRule = call ensureNonRenewableRule { tenant: '#(universityTenant)', okapitoken: '#(uniOkapitoken)', patronGroupId: '#(patron.groupId)' }
    * def memberLoanPolicyId = memberRule.policyId
    # The renewal falls back to the central rules unless mod-circulation recognises the ECS loan, so central gets the same kind of rule
    * def centralRule = call ensureNonRenewableRule { tenant: '#(centralTenant)', okapitoken: '#(centralOkapitoken)', patronGroupId: '#(patron.groupId)' }
    # mod-circulation refreshes its rules cache asynchronously: wait until both tenants resolve the new policies
    # (a patron-group rule matches any item, so the central check uses the central ECS item attributes)
    * configure retry = { count: 24, interval: 5000 }
    * configure headers = headersCentral
    Given path 'circulation/rules/loan-policy'
    And param item_type_id = ecsMaterialTypeId
    And param loan_type_id = ecsLoanTypeId
    And param patron_type_id = patron.groupId
    And param location_id = ecsLocationId
    And retry until responseStatus == 200 && response.loanPolicyId == centralRule.policyId
    When method GET
    Then status 200

    * configure headers = headersUniversity
    Given path 'circulation/rules/loan-policy'
    And param item_type_id = uniMaterialTypeId
    And param loan_type_id = uniLoanTypeId
    And param patron_type_id = patron.groupId
    And param location_id = uniLocationId
    And retry until responseStatus == 200 && response.loanPolicyId == memberLoanPolicyId
    When method GET
    Then status 200

    # Prerequisites: check the item in at a member tenant service point other than the pickup one
    Given path 'circulation/check-in-by-barcode'
    And request { itemBarcode: '#(inventory.itemBarcode)', servicePointId: '#(uniServicePointId)', checkInDate: '#(java.time.Instant.now().toString())' }
    When method POST
    Then status 200
    And match response.item.status.name == 'In transit'
    And match response.item.inTransitDestinationServicePointId == ecsServicePointId

    # mod-tlr and mod-dcb move the central request in transit as well (asynchronous)
    * configure headers = headersCentral
    * configure retry = { count: 20, interval: 15000 }
    Given path 'request-storage/requests', ecsRequestId
    And retry until responseStatus == 200 && response.status == 'Open - In transit'
    When method GET
    Then status 200

    # Prerequisites: check the item in at the pickup service point in the central tenant
    Given path 'circulation/check-in-by-barcode'
    And request { itemBarcode: '#(inventory.itemBarcode)', servicePointId: '#(ecsServicePointId)', checkInDate: '#(java.time.Instant.now().toString())' }
    When method POST
    Then status 200
    And match response.item.status.name == 'Awaiting pickup'

    Given path 'request-storage/requests', ecsRequestId
    When method GET
    Then status 200
    And match response.status == 'Open - Awaiting pickup'

    # mod-dcb then makes the member tenant's item await pickup; the ECS check-out below dry-runs a check-out of that item
    * configure headers = headersUniversity
    Given path 'item-storage/items', inventory.itemId
    And retry until responseStatus == 200 && response.status.name == 'Awaiting pickup'
    When method GET
    Then status 200

    # Prerequisites: check the item out to the patron in the central tenant, through mod-circulation-bff like the Check out app
    * configure headers = headersCentral
    Given path 'circulation-bff/loans/check-out-by-barcode'
    And request { itemBarcode: '#(inventory.itemBarcode)', userBarcode: '#(patron.requesterBarcode)', servicePointId: '#(ecsServicePointId)' }
    When method POST
    Then status 200
    And match response.userId == patron.requesterId
    # The loan carries the member tenant's non-renewable policy, copied into the central tenant by mod-tlr
    And match response.loanPolicyId == memberLoanPolicyId
    * def loanId = response.id

    Given path 'loan-policy-storage/loan-policies', memberLoanPolicyId
    When method GET
    Then status 200
    And match response.renewable == false

    # Prerequisites: the loan has never been renewed
    Given path 'loan-storage/loans', loanId
    When method GET
    Then status 200
    And match response.status.name == 'Open'
    * def renewalCountBefore = karate.get('response.renewalCount', 0)
    And match renewalCountBefore == 0
    * def dueDateBefore = response.dueDate

    # The renewal requests use the patron and item barcodes and a service point of the central tenant
    * def overrideDueDate = java.time.Instant.now().plus(java.time.Duration.ofDays(90)).toString()

    # 1. Override renewal with an empty comment
    Given path 'circulation/renew-by-barcode'
    And request
      """
      {
        "userBarcode": "#(patron.requesterBarcode)",
        "itemBarcode": "#(inventory.itemBarcode)",
        "servicePointId": "#(ecsServicePointId)",
        "overrideBlocks": {
          "patronBlock": {},
          "renewalBlock": {},
          "renewalDueDateRequiredBlock": { "dueDate": "#(overrideDueDate)" },
          "comment": ""
        }
      }
      """
    When method POST
    Then status 422
    And match response.errors == '#[1]'
    And match response.errors[0].code == 'OVERRIDE_RENEWAL_COMMENT_REQUIRED'
    And match response.errors[0].message == 'Override renewal request must have a comment'
    And match response.errors[0].parameters[0].key == 'comment'
    And match response.errors[0].parameters[0].value == null

    # 2. Override renewal with a comment and an empty due date
    # A policy that does not allow renewals cannot calculate a new due date, so the override must provide one
    Given path 'circulation/renew-by-barcode'
    And request
      """
      {
        "userBarcode": "#(patron.requesterBarcode)",
        "itemBarcode": "#(inventory.itemBarcode)",
        "servicePointId": "#(ecsServicePointId)",
        "overrideBlocks": {
          "patronBlock": {},
          "renewalBlock": {},
          "renewalDueDateRequiredBlock": { "dueDate": "" },
          "comment": "Comment"
        }
      }
      """
    When method POST
    Then status 422
    And match response.errors == '#[1]'
    And match response.errors[0].code == 'OVERRIDE_RENEWAL_DUE_DATE_REQUIRED'
    And match response.errors[0].message == 'New due date must be specified when due date calculation fails'
    And match response.errors[0].parameters[0].key == 'dueDate'
    # mod-circulation sends the string "null" here (RenewalValidator.errorForDueDate), as the case expects
    And match response.errors[0].parameters[0].value == 'null'

    # 3. The loan is not renewed: "Renewal count" is 0 for the patron's loan in the central tenant
    Given path 'loan-storage/loans', loanId
    When method GET
    Then status 200
    And match response.status.name == 'Open'
    And match response.dueDate == dueDateBefore
    * def renewalCountAfter = karate.get('response.renewalCount', 0)
    And match renewalCountAfter == 0
