@ignore
Feature: Reusable setup helpers for mediated-requests scenarios

  # Parameters accepted by @CreatePatronUser:
  #   uniOkapitoken  - university tenant token
  #   universityTenant
  #   collegeOkapitoken - college tenant token
  #   collegeTenant
  #   centralOkapitoken - central tenant token
  #   centralTenant
  #   patronTenant, patronOkapitoken - optional patron's home tenant (defaults to university)
  # Returns: requesterId, requesterBarcode, groupId

  # Parameters accepted by @CreateSharedInstanceWithItemInUniversity:
  #   centralOkapitoken, uniOkapitoken, centralTenant, universityTenant,
  #   consortiumId, mrInstanceTypeId, mrUniLocationId, mrUniHoldingsSourceId,
  #   mrMaterialTypeId, mrLoanTypeId, instanceTitle
  # Returns: inventory (instanceId, holdingId, itemId, itemBarcode)

  # Parameters accepted by @CreateSharedInstanceWithItemInCollege:
  #   centralOkapitoken, uniOkapitoken, collegeOkapitoken,
  #   centralTenant, universityTenant, collegeTenant,
  #   consortiumId, mrInstanceTypeId, mrCollegeLocationId, mrCollegeHoldingsSourceId,
  #   mrMaterialTypeId, mrLoanTypeId, instanceTitle
  # Returns: inventory (instanceId, holdingId, itemId, itemBarcode)

  Background:
    * url baseUrl

  @CreatePatronUser
  Scenario: create a patron in its home tenant, with the same group in university, college and central
    * def groupId = uuid()
    * def groupName = "mr-grp-" + randomMillis()

    * configure headers = { 'Content-Type': 'application/json', 'Accept': 'application/json', 'x-okapi-token': '#(uniOkapitoken)', 'x-okapi-tenant': '#(universityTenant)' }
    Given path 'groups'
    And request { id: '#(groupId)', group: '#(groupName)', desc: 'Mediated request test group', expirationOffsetInDays: '60' }
    When method POST
    Then status 201

    * configure headers = { 'Content-Type': 'application/json', 'Accept': 'application/json', 'x-okapi-token': '#(collegeOkapitoken)', 'x-okapi-tenant': '#(collegeTenant)' }
    Given path 'groups'
    And request { id: '#(groupId)', group: '#(groupName)', desc: 'Mediated request test group', expirationOffsetInDays: '60' }
    When method POST
    Then status 201

    * configure headers = { 'Content-Type': 'application/json', 'Accept': 'application/json', 'x-okapi-token': '#(centralOkapitoken)', 'x-okapi-tenant': '#(centralTenant)' }
    Given path 'groups'
    And request { id: '#(groupId)', group: '#(groupName)', desc: 'Mediated request test group', expirationOffsetInDays: '60' }
    When method POST
    Then status 201

    * def patronTenant = karate.get('patronTenant', universityTenant)
    * def patronOkapitoken = karate.get('patronOkapitoken', uniOkapitoken)
    * configure headers = { 'Content-Type': 'application/json', 'Accept': 'application/json', 'x-okapi-token': '#(patronOkapitoken)', 'x-okapi-tenant': '#(patronTenant)' }
    * def requesterId = uuid()
    * def requesterBarcode = 'MR-USER-' + randomMillis()
    Given path 'users'
    And request
      """
      {
        "id": "#(requesterId)",
        "username": "#(requesterBarcode)",
        "barcode": "#(requesterBarcode)",
        "active": true,
        "type": "patron",
        "patronGroup": "#(groupId)",
        "personal": { "lastName": "MRTest", "firstName": "Requester", "email": "mr-test@test.com", "preferredContactTypeId": "002", "addresses": [] },
        "departments": [],
        "expirationDate": "2028-12-31T23:59:59.000+00:00"
      }
      """
    When method POST
    Then status 201

  @CreateSharedInstanceWithItemInUniversity
  Scenario: create instance in central, share to university, create holding and item
    * def okapitoken = centralOkapitoken
    * def instanceTypeId = mrInstanceTypeId
    * def locationId = mrUniLocationId
    * def holdingsSourceId = mrUniHoldingsSourceId
    * def materialTypeId = mrMaterialTypeId
    * def loanTypeId = mrLoanTypeId
    * def setupInventory = read('classpath:vega/ecs-requests/ecs-inventory-setup.feature@CreateItemForSharedInstanceInUniversity')
    * def inventory = call setupInventory { okapitoken: '#(okapitoken)', centralTenant: '#(centralTenant)', consortiumId: '#(consortiumId)', uniOkapitoken: '#(uniOkapitoken)', universityTenant: '#(universityTenant)', instanceTypeId: '#(instanceTypeId)', locationId: '#(locationId)', holdingsSourceId: '#(holdingsSourceId)', materialTypeId: '#(materialTypeId)', loanTypeId: '#(loanTypeId)', instanceTitle: '#(instanceTitle)' }

  @CreateSharedInstanceWithItemInCollege
  Scenario: create instance in central, share to university and college, create holding and item in college
    * def okapitoken = centralOkapitoken
    * def instanceTypeId = mrInstanceTypeId
    * def locationId = mrCollegeLocationId
    * def holdingsSourceId = mrCollegeHoldingsSourceId
    * def materialTypeId = mrMaterialTypeId
    * def loanTypeId = mrLoanTypeId
    * def setupInventory = read('classpath:vega/ecs-requests/ecs-inventory-setup.feature@CreateItemForSharedInstanceInCollege')
    * def inventory = call setupInventory { okapitoken: '#(okapitoken)', centralTenant: '#(centralTenant)', consortiumId: '#(consortiumId)', uniOkapitoken: '#(uniOkapitoken)', universityTenant: '#(universityTenant)', collegeOkapitoken: '#(collegeOkapitoken)', collegeTenant: '#(collegeTenant)', instanceTypeId: '#(instanceTypeId)', locationId: '#(locationId)', holdingsSourceId: '#(holdingsSourceId)', materialTypeId: '#(materialTypeId)', loanTypeId: '#(loanTypeId)', instanceTitle: '#(instanceTitle)' }

  # Parameters accepted by @EnsureNonRenewableGroupRule (run once per tenant), returns policyId:
  #   tenant, okapitoken - tenant to configure
  #   patronGroupId      - patron group UUID the non-renewable rule is scoped to
  # Creates a non-renewable loan policy and a circulation rule `g <patronGroupId>: l <policy>` appended
  # to the tenant's CURRENT rules, unless a rule for that group already exists.
  #
  # Why the patron group and not the item: in the mediated-request flow the item checked out in the secure
  # tenant is a DCB virtual item whose loan type / material type are set by the DCB layer, not by the lender's
  # item, so rules keyed on those never match. The patron group is chosen by the test, and the default rules
  # contain only a fallback policy, so this rule is the only criterion that matches. Every scenario creates its
  # own group (createPatronUser), so no other scenario's loans are affected.
  # Rules are read and written through mod-circulation's own /circulation/rules endpoint, NOT
  # circulation-rules-storage: a rule written straight to storage was never picked up by mod-circulation
  # (the rules resolver still reported patronGroupMatch=false minutes later), whereas the mod-circulation
  # endpoint validates the rule text and refreshes mod-circulation's rules cache.
  @EnsureNonRenewableGroupRule
  Scenario: add a non-renewable loan policy rule for a patron group if missing
    * configure headers = { 'Content-Type': 'application/json', 'Accept': '*/*', 'x-okapi-token': '#(okapitoken)', 'x-okapi-tenant': '#(tenant)' }

    Given path 'circulation/rules'
    When method GET
    Then status 200
    * def currentRules = response.rulesAsText
    * def needsRule = currentRules.indexOf(patronGroupId) < 0
    * def added = needsRule ? karate.call('classpath:vega/mediated-requests/mediated-requests-init-data.feature@AddNonRenewableGroupRule', { tenant: tenant, okapitoken: okapitoken, patronGroupId: patronGroupId, currentRules: currentRules }) : null
    # Returns: policyId - the non-renewable loan policy the rule points at (new, or parsed from an existing rule)
    * def existingPolicyId = function(rules, groupId) { var m = new RegExp('g ' + groupId + ': l ([0-9a-f-]{36})').exec(rules); return m ? m[1] : null }
    * def policyId = added ? added.policyId : existingPolicyId(currentRules, patronGroupId)

  @AddNonRenewableGroupRule
  Scenario: create a non-renewable loan policy and append a rule for the patron group
    * configure headers = { 'Content-Type': 'application/json', 'Accept': '*/*', 'x-okapi-token': '#(okapitoken)', 'x-okapi-tenant': '#(tenant)' }
    * def policyId = uuid()
    * def policyName = 'MR Non-Renewable Loan Policy ' + tenant + '-' + randomMillis()
    Given path 'loan-policy-storage/loan-policies'
    And request
      """
      {
        "id": "#(policyId)",
        "name": "#(policyName)",
        "loanable": true,
        "loansPolicy": {
          "profileId": "Rolling",
          "period": { "duration": 1, "intervalId": "Months" },
          "closedLibraryDueDateManagementId": "CURRENT_DUE_DATE"
        },
        "renewable": false
      }
      """
    When method POST
    Then status 201

    # mod-circulation only accepts a rule that names one policy of EVERY type (l, o, i, r, n), so reuse the
    # tenant's fallback policies for every type except the loan policy.
    * def fallbackPolicies =
      """
      function(rules) {
        var m = /fallback-policy:([^\n]*)/.exec(rules);
        if (!m) karate.fail('No fallback-policy found in circulation rules: ' + rules);
        var t = m[1].trim().split(/\s+/);
        var out = {};
        for (var i = 0; i + 1 < t.length; i += 2) out[t[i]] = t[i + 1];
        return out;
      }
      """
    * def fb = fallbackPolicies(currentRules)
    * def newRules = currentRules + '\ng ' + patronGroupId + ': l ' + policyId + ' o ' + fb.o + ' i ' + fb.i + ' r ' + fb.r + ' n ' + fb.n
    Given path 'circulation/rules'
    And request { "rulesAsText": "#(newRules)" }
    When method PUT
    Then status 204
