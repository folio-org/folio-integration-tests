Feature: helpers for platform application and event dependency features

  # Every scenario is called with an argument map that contains masterToken. None of the request helpers asserts
  # the response status, so callers can use them for both accepted and rejected requests. They return:
  #   status     - HTTP status of the request
  #   body       - response body
  #   bodyText   - response body as text, for `contains` checks on error details (the details of a cancelled flow
  #                are in errors[0].parameters, not in errors[0].message)
  #   flowHeader - value of the x-mgr-tenant-entitlement-flow-id response header, when present

  Background:
    * url baseUrl
    * configure readTimeout = 3000000

  @registerApp
  Scenario: register an application descriptor (with dependency validation) and return its id
    Given path 'applications'
    And param check = true
    And header Authorization = 'Bearer ' + __arg.masterToken
    And request __arg.descriptor
    When method post
    Then status 201
    * def applicationId = response.id

  @registerAppRaw
  Scenario: register an application descriptor without asserting the status
    Given path 'applications'
    And param check = true
    And header Authorization = 'Bearer ' + __arg.masterToken
    And request __arg.descriptor
    When method post
    * def status = responseStatus
    * def body = response
    * def bodyText = karate.toString(response)

  @platformPost
  Scenario: POST /entitlements/platform
    Given path 'entitlements', 'platform'
    And header Authorization = 'Bearer ' + __arg.masterToken
    And header X-Okapi-Token = __arg.masterToken
    And request { applications: '#(__arg.applications)' }
    When method post
    * def status = responseStatus
    * def body = response
    * def bodyText = karate.toString(response)
    * def flowHeader = responseHeaders['x-mgr-tenant-entitlement-flow-id'] ? responseHeaders['x-mgr-tenant-entitlement-flow-id'][0] : null

  @platformPut
  Scenario: PUT /entitlements/platform
    Given path 'entitlements', 'platform'
    And header Authorization = 'Bearer ' + __arg.masterToken
    And header X-Okapi-Token = __arg.masterToken
    And request { applications: '#(__arg.applications)' }
    When method put
    * def status = responseStatus
    * def body = response
    * def bodyText = karate.toString(response)
    * def flowHeader = responseHeaders['x-mgr-tenant-entitlement-flow-id'] ? responseHeaders['x-mgr-tenant-entitlement-flow-id'][0] : null

  @platformDelete
  Scenario: DELETE /entitlements/platform
    Given path 'entitlements', 'platform'
    And header Authorization = 'Bearer ' + __arg.masterToken
    And header X-Okapi-Token = __arg.masterToken
    And request { applications: '#(__arg.applications)' }
    When method delete
    * def status = responseStatus
    * def body = response
    * def bodyText = karate.toString(response)
    * def flowHeader = responseHeaders['x-mgr-tenant-entitlement-flow-id'] ? responseHeaders['x-mgr-tenant-entitlement-flow-id'][0] : null

  @platformValidate
  Scenario: validate-only request for a platform operation (type: platform_entitle, platform_upgrade or platform_revoke)
    # NOT USABLE YET (MGRENTITLE-214 is not published): POST /entitlements/validate requires a tenantId, so platform
    # requests (no tenant) are answered with 400 "tenantId must not be null". Scenarios that use this helper are @Ignore.
    # Replace this request with the real validate-only contract when it is known.
    Given path 'entitlements', 'validate'
    And param entitlementRequestType = __arg.type
    And header Authorization = 'Bearer ' + __arg.masterToken
    And header X-Okapi-Token = __arg.masterToken
    And request { applications: '#(__arg.applications)' }
    When method post
    * def status = responseStatus
    * def body = response
    * def bodyText = karate.toString(response)

  @tenantValidate
  Scenario: validate-only request for a tenant operation (type: entitle, upgrade or state) with an optional validator
    * def validator = __arg.validator
    Given path 'entitlements', 'validate'
    And param entitlementRequestType = __arg.type
    And param validator = validator
    And header Authorization = 'Bearer ' + __arg.masterToken
    And header X-Okapi-Token = __arg.masterToken
    And request { tenantId: '#(__arg.tenantId)', applications: '#(__arg.applications)' }
    When method post
    * def status = responseStatus
    * def body = response
    * def bodyText = karate.toString(response)

  @tenantEntitleRaw
  Scenario: POST /entitlements without asserting the status
    # async defaults to true; pass async: false for requests that are expected to be rejected, because a rejection
    # of an async request is reported by the flow, not by the response status
    * def asyncMode = __arg.async == null ? true : __arg.async
    Given path 'entitlements'
    And param async = asyncMode
    And param purgeOnRollback = false
    And header Authorization = 'Bearer ' + __arg.masterToken
    And header X-Okapi-Token = __arg.masterToken
    And request { tenantId: '#(__arg.tenantId)', applications: '#(__arg.applications)' }
    When method post
    * def status = responseStatus
    * def body = response
    * def bodyText = karate.toString(response)

  @tenantUpgradeRaw
  Scenario: PUT /entitlements without asserting the status
    # async defaults to true; pass async: false for requests that are expected to be rejected, because a rejection
    # of an async request is reported by the flow, not by the response status
    * def asyncMode = __arg.async == null ? true : __arg.async
    Given path 'entitlements'
    And param async = asyncMode
    And header Authorization = 'Bearer ' + __arg.masterToken
    And header X-Okapi-Token = __arg.masterToken
    And request { tenantId: '#(__arg.tenantId)', applications: '#(__arg.applications)' }
    When method put
    * def status = responseStatus
    * def body = response
    * def bodyText = karate.toString(response)

  @tenantRevokeRaw
  Scenario: DELETE /entitlements without asserting the status
    # async defaults to true; pass async: false for requests that are expected to be rejected, because a rejection
    # of an async request is reported by the flow, not by the response status
    * def asyncMode = __arg.async == null ? true : __arg.async
    Given path 'entitlements'
    And param async = asyncMode
    And param purge = true
    And header Authorization = 'Bearer ' + __arg.masterToken
    And header X-Okapi-Token = __arg.masterToken
    And request { tenantId: '#(__arg.tenantId)', applications: '#(__arg.applications)' }
    When method delete
    * def status = responseStatus
    * def body = response
    * def bodyText = karate.toString(response)

  @tenantStateRaw
  Scenario: PUT /entitlements/state without asserting the status
    # async defaults to true; pass async: false for requests that are expected to be rejected, because a rejection
    # of an async request is reported by the flow, not by the response status
    * def asyncMode = __arg.async == null ? true : __arg.async
    Given path 'entitlements', 'state'
    And param async = asyncMode
    And header Authorization = 'Bearer ' + __arg.masterToken
    And header X-Okapi-Token = __arg.masterToken
    And request { tenantId: '#(__arg.tenantId)', applications: '#(__arg.applications)' }
    When method put
    * def status = responseStatus
    * def body = response
    * def bodyText = karate.toString(response)

  @jointState
  Scenario: joint platform and tenant change
    # ASSUMPTION (MGRENTITLE-214 is not published yet): the contract below is a placeholder. Adjust only this scenario
    # when the real request of a joint platform and tenant change is known.
    Given path 'entitlements', 'state'
    And param async = true
    And header Authorization = 'Bearer ' + __arg.masterToken
    And header X-Okapi-Token = __arg.masterToken
    And request { tenantId: '#(__arg.tenantId)', applications: '#(__arg.applications)', platformApplications: '#(__arg.platformApplications)' }
    When method put
    * def status = responseStatus
    * def body = response
    * def bodyText = karate.toString(response)

  @tenantEntitle
  Scenario: entitle a tenant, require 201 and wait for the flow to finish
    * def submitted = call read('@tenantEntitleRaw') __arg
    * match submitted.status == 201
    * def waited = call read('@waitForFlow') { flowId: '#(submitted.body.flowId)', masterToken: '#(__arg.masterToken)' }
    * def flowResponse = waited.flowResponse

  @tenantUpgrade
  Scenario: upgrade a tenant, require 200 and wait for the flow to finish
    * def submitted = call read('@tenantUpgradeRaw') __arg
    * match submitted.status == 200
    * def waited = call read('@waitForFlow') { flowId: '#(submitted.body.flowId)', masterToken: '#(__arg.masterToken)' }
    * def flowResponse = waited.flowResponse

  @tenantRevoke
  Scenario: revoke from a tenant, require 200 and wait for the flow to finish
    * def submitted = call read('@tenantRevokeRaw') __arg
    * match submitted.status == 200
    * def waited = call read('@waitForFlow') { flowId: '#(submitted.body.flowId)', masterToken: '#(__arg.masterToken)' }
    * def flowResponse = waited.flowResponse

  @waitForFlow
  Scenario: poll an entitlement flow until it reaches a terminal state
    * configure retry = { count: 40, interval: 15000 }
    Given path 'entitlement-flows', __arg.flowId
    And param includeStages = true
    And header Authorization = 'Bearer ' + __arg.masterToken
    * retry until response.status == 'finished' || response.status == 'cancelled' || response.status == 'cancellation_failed' || response.status == 'failed'
    When method get
    Then status 200
    * def flowResponse = response

  @tenantEntitlements
  Scenario: list the application ids entitled to a tenant
    Given path 'entitlements'
    And param query = 'tenantId==' + __arg.tenantId
    And param limit = 500
    And header Authorization = 'Bearer ' + __arg.masterToken
    When method get
    Then status 200
    * def applicationIds = karate.map(response.entitlements, function(e) { return e.applicationId; })

  @applicationEntitlements
  Scenario: list the tenant entitlements of an application (platform applications never have any)
    Given path 'entitlements'
    And param query = 'applicationId==' + __arg.applicationId
    And param limit = 500
    And header Authorization = 'Bearer ' + __arg.masterToken
    When method get
    Then status 200
    * def totalRecords = response.totalRecords

  @cleanup
  Scenario: best-effort removal of everything a scenario created
    # Order matters: tenants first (drops tenant entitlements), then platform entitlements,
    # then the applications. Statuses are intentionally not asserted.
    * def tenantIds = __arg.tenantIds || []
    * def platformApplicationIds = __arg.platformApplicationIds || []
    * def applicationIds = __arg.applicationIds || []
    * def token = __arg.masterToken
    * def deleteTenant =
      """
      function(id) {
        karate.call('classpath:eureka/mgr-tenant-entitlements/reusable/platform-helpers.feature@deleteTenantRaw', { tenantId: id, masterToken: token });
      }
      """
    * def revokePlatform =
      """
      function(id) {
        karate.call('classpath:eureka/mgr-tenant-entitlements/reusable/platform-helpers.feature@platformDelete', { applications: [id], masterToken: token });
      }
      """
    * def deleteApp =
      """
      function(id) {
        karate.call('classpath:eureka/mgr-tenant-entitlements/reusable/platform-helpers.feature@deleteAppRaw', { applicationId: id, masterToken: token });
      }
      """
    * eval karate.forEach(tenantIds, deleteTenant)
    # Two passes remove dependents that were listed after the applications they depend on.
    * eval karate.forEach(platformApplicationIds, revokePlatform)
    * eval karate.forEach(platformApplicationIds, revokePlatform)
    * eval karate.forEach(applicationIds, deleteApp)
    * eval karate.forEach(applicationIds, deleteApp)

  @deleteTenantRaw
  Scenario: delete a tenant without asserting the status
    Given path 'tenants', __arg.tenantId
    And param purgeKafkaTopics = true
    And header Authorization = 'Bearer ' + __arg.masterToken
    And header X-Okapi-Token = __arg.masterToken
    When method delete

  @deleteAppRaw
  Scenario: delete an application without asserting the status
    Given path 'applications', __arg.applicationId
    And header Authorization = 'Bearer ' + __arg.masterToken
    And header X-Okapi-Token = __arg.masterToken
    When method delete
