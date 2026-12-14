Feature: entitle and revoke applications of a tenant (entitlement-lifecycle)

  # FAT-26168: happy path of POST / GET / DELETE /entitlements.
  # The tenant is created by this feature and nothing else uses it, so the scenarios are safe on a shared environment.
  # Each scenario starts from a tenant without entitlements and revokes what it entitled; the afterFeature hook revokes
  # whatever a failed scenario left behind and deletes the tenant.

  Background:
    * url baseUrl
    * configure readTimeout = 3000000
    * def keycloakResponse = callonce read('classpath:common/eureka/keycloak.feature@getKeycloakMasterToken')
    * def masterToken = keycloakResponse.response.access_token
    * def support = 'classpath:eureka/mgr-tenant-entitlements/util/entitlement-test-support.feature'
    * def flowSupport = 'classpath:eureka/mgr-tenant-entitlements/util/entitlement-flow-support.feature'
    * def firstAppName = 'app-platform-minimal'
    * def secondAppName = 'app-licenses'
    * def setup = callonce read(support + '@createTenant') { tenantPrefix: 'entlife' }
    * def tenantId = setup.tenantId
    * def tenantName = setup.tenantName
    * def firstApp = callonce read(support + '@findApplicationId') { masterToken: '#(masterToken)', applicationName: '#(firstAppName)' }
    * def secondApp = callonce read(support + '@findApplicationId') { masterToken: '#(masterToken)', applicationName: '#(secondAppName)' }
    * def firstAppId = firstApp.applicationId
    * def secondAppId = secondApp.applicationId
    * configure afterFeature = function() { karate.call(support + '@deleteEntitledTenant', { masterToken: masterToken, tenantId: tenantId }) }

  @Positive
  Scenario: entitle an application synchronously, find the entitlement and revoke it
    # POST /entitlements without async returns once the flow is done.
    Given path 'entitlements'
    And header Authorization = 'Bearer ' + masterToken
    And header X-Okapi-Token = masterToken
    And request { tenantId: '#(tenantId)', applications: ['#(firstAppId)'] }
    When method post
    Then status 201
    * match response.flowId == '#uuid'
    * match response.totalRecords == 1
    * match response.entitlements == '#[1]'
    * match response.entitlements[0].applicationId == firstAppId
    * match response.entitlements[0].tenantId == tenantId
    * def entitleFlowId = response.flowId

    * def entitleFlow = call read(flowSupport + '@waitForFlow') { flowId: '#(entitleFlowId)', masterToken: '#(masterToken)' }
    * match entitleFlow.flowResponse.status == 'finished'
    * match entitleFlow.flowResponse.type == 'entitle'
    * match entitleFlow.flowResponse.tenantId == tenantId

    # Found by tenant id.
    Given path 'entitlements'
    And param query = 'tenantId==' + tenantId
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.totalRecords == 1
    * match response.entitlements == '#[1]'
    * match response.entitlements[0].applicationId == firstAppId
    * match response.entitlements[0].tenantId == tenantId

    # Found by tenant name, with the modules of the application. This variant requires the X-Okapi-Token header.
    Given path 'entitlements'
    And param tenant = tenantName
    And param includeModules = true
    And header Authorization = 'Bearer ' + masterToken
    And header X-Okapi-Token = masterToken
    When method get
    Then status 200
    * match response.totalRecords == 1
    * match response.entitlements[0].applicationId == firstAppId
    * match response.entitlements[0].modules == '#[_ > 0]'
    * match each response.entitlements[0].modules == '#string'

    # GET /entitlements/{tenantName}/applications returns the descriptor of the entitled application.
    Given path 'entitlements', tenantName, 'applications'
    And header Authorization = 'Bearer ' + masterToken
    And header X-Okapi-Token = masterToken
    And header X-Okapi-Tenant = tenantName
    When method get
    Then status 200
    * match response.applicationDescriptors == '#[1]'
    * match response.applicationDescriptors[0].id == firstAppId

    # Revoke synchronously: the response lists the revoked entitlement.
    Given path 'entitlements'
    And param purge = true
    And header Authorization = 'Bearer ' + masterToken
    And header X-Okapi-Token = masterToken
    And request { tenantId: '#(tenantId)', applications: ['#(firstAppId)'] }
    When method delete
    Then status 200
    * match response.flowId == '#uuid'
    * match response.entitlements == '#[1]'
    * match response.entitlements[0].applicationId == firstAppId
    * match response.entitlements[0].tenantId == tenantId
    * def revokeFlowId = response.flowId

    * def revokeFlow = call read(flowSupport + '@waitForFlow') { flowId: '#(revokeFlowId)', masterToken: '#(masterToken)' }
    * match revokeFlow.flowResponse.status == 'finished'
    * match revokeFlow.flowResponse.type == 'revoke'

    Given path 'entitlements'
    And param query = 'tenantId==' + tenantId
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.totalRecords == 0
    * match response.entitlements == '#[0]'

  @Positive
  Scenario: entitle several applications in one asynchronous request, list them page by page and revoke them
    Given path 'entitlements'
    And param async = true
    And header Authorization = 'Bearer ' + masterToken
    And header X-Okapi-Token = masterToken
    And request { tenantId: '#(tenantId)', applications: ['#(firstAppId)', '#(secondAppId)'] }
    When method post
    Then status 201
    * match response.flowId == '#uuid'
    * def entitleFlowId = response.flowId

    * def entitleFlow = call read(flowSupport + '@waitForFlow') { flowId: '#(entitleFlowId)', masterToken: '#(masterToken)' }
    * match entitleFlow.flowResponse.status == 'finished'
    * match entitleFlow.flowResponse.applicationFlows == '#[2]'
    * def flowApplicationIds = karate.map(entitleFlow.flowResponse.applicationFlows, f => f.applicationId)
    * match flowApplicationIds contains only ['#(firstAppId)', '#(secondAppId)']
    * match each entitleFlow.flowResponse.applicationFlows contains { status: 'finished', type: 'entitle' }

    Given path 'entitlements'
    And param query = 'tenantId==' + tenantId
    And param includeModules = true
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.totalRecords == 2
    * match response.entitlements == '#[2]'
    * def entitledIds = karate.map(response.entitlements, e => e.applicationId)
    * match entitledIds contains only ['#(firstAppId)', '#(secondAppId)']
    * match each response.entitlements contains { tenantId: '#(tenantId)', modules: '#[_ > 0]' }

    # The total stays 2 while the pages hold one entitlement each, and together they cover both applications.
    Given path 'entitlements'
    And param query = 'tenantId==' + tenantId
    And param limit = 1
    And param offset = 0
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.totalRecords == 2
    * match response.entitlements == '#[1]'
    * def pageOneId = response.entitlements[0].applicationId

    Given path 'entitlements'
    And param query = 'tenantId==' + tenantId
    And param limit = 1
    And param offset = 1
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.totalRecords == 2
    * match response.entitlements == '#[1]'
    * def pageTwoId = response.entitlements[0].applicationId
    * def pagedIds = ['#(pageOneId)', '#(pageTwoId)']
    * match pagedIds contains only ['#(firstAppId)', '#(secondAppId)']

    # A CQL query narrows the result to one application.
    Given path 'entitlements'
    And param query = 'tenantId==' + tenantId + ' and applicationId=="' + secondAppId + '"'
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.totalRecords == 1
    * match response.entitlements[0].applicationId == secondAppId

    # Both applications are revoked by one request.
    Given path 'entitlements'
    And param async = true
    And param purge = true
    And header Authorization = 'Bearer ' + masterToken
    And header X-Okapi-Token = masterToken
    And request { tenantId: '#(tenantId)', applications: ['#(firstAppId)', '#(secondAppId)'] }
    When method delete
    Then status 200
    * match response.flowId == '#uuid'
    * def revokeFlowId = response.flowId

    * def revokeFlow = call read(flowSupport + '@waitForFlow') { flowId: '#(revokeFlowId)', masterToken: '#(masterToken)' }
    * match revokeFlow.flowResponse.status == 'finished'
    * match revokeFlow.flowResponse.type == 'revoke'
    * match revokeFlow.flowResponse.applicationFlows == '#[2]'
    * match each revokeFlow.flowResponse.applicationFlows contains { status: 'finished', type: 'revoke' }

    Given path 'entitlements'
    And param query = 'tenantId==' + tenantId
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.totalRecords == 0

  @Positive
  Scenario: a revoked application can be entitled again
    * def entitled = call read(flowSupport + '@submitEntitle') { tenantId: '#(tenantId)', applicationId: '#(firstAppId)', masterToken: '#(masterToken)' }
    * match entitled.flowResponse.status == 'finished'

    * def revoked = call read(flowSupport + '@submitRevoke') { tenantId: '#(tenantId)', applicationId: '#(firstAppId)', masterToken: '#(masterToken)' }
    * match revoked.flowResponse.status == 'finished'

    * def entitledAgain = call read(flowSupport + '@submitEntitle') { tenantId: '#(tenantId)', applicationId: '#(firstAppId)', masterToken: '#(masterToken)' }
    * match entitledAgain.flowResponse.status == 'finished'
    * match entitledAgain.flowResponse.id != entitled.flowResponse.id

    Given path 'entitlements'
    And param query = 'tenantId==' + tenantId
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.totalRecords == 1
    * match response.entitlements[0].applicationId == firstAppId

    * def revokedAgain = call read(flowSupport + '@submitRevoke') { tenantId: '#(tenantId)', applicationId: '#(firstAppId)', masterToken: '#(masterToken)' }
    * match revokedAgain.flowResponse.status == 'finished'
