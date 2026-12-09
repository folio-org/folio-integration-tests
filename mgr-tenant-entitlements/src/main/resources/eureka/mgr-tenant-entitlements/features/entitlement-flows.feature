Feature: entitlement flows of entitle and revoke requests (entitlement-flows)

  # FAT-26168: GET /entitlement-flows, /entitlement-flows/{flowId}, /application-flows and its stages, read for the
  # flows that an entitle and a revoke request leave behind.
  # The tenant is created by this feature and nothing else uses it, so the scenarios are safe on a shared environment.
  # The scenarios depend on each other: the entitle flow is created in the Background, the revoke flow in the last
  # scenario, and the afterFeature hook deletes the tenant.

  Background:
    * url baseUrl
    * configure readTimeout = 3000000
    * def keycloakResponse = callonce read('classpath:common/eureka/keycloak.feature@getKeycloakMasterToken')
    * def masterToken = keycloakResponse.response.access_token
    * def support = 'classpath:eureka/mgr-tenant-entitlements/util/entitlement-test-support.feature'
    * def flowSupport = 'classpath:eureka/mgr-tenant-entitlements/util/entitlement-flow-support.feature'
    * def setup = callonce read(support + '@createEntitledTenant') { masterToken: '#(masterToken)', applicationName: 'app-platform-minimal', tenantPrefix: 'entflow' }
    * def tenantId = setup.tenantId
    * def applicationId = setup.applicationId
    * def entitleFlowId = setup.entitled.flowResponse.id
    * configure afterFeature = function() { karate.call(support + '@deleteEntitledTenant', { masterToken: masterToken, tenantId: tenantId }) }

  @Positive
  Scenario: get the flow of an entitle request by id
    Given path 'entitlement-flows', entitleFlowId
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.id == entitleFlowId
    * match response.tenantId == tenantId
    * match response.type == 'entitle'
    * match response.status == 'finished'
    * match response.startedAt == '#string'
    * match response.finishedAt == '#string'

  @Positive
  Scenario: get the flow of an entitle request with its application flows and stages
    Given path 'entitlement-flows', entitleFlowId
    And param includeStages = true
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.status == 'finished'
    * match response.applicationFlows == '#[1]'
    * match response.applicationFlows[0].applicationId == applicationId
    * match response.applicationFlows[0].tenantId == tenantId
    * match response.applicationFlows[0].flowId == entitleFlowId
    * match response.applicationFlows[0].type == 'entitle'
    * match response.applicationFlows[0].status == 'finished'
    * def stages = response.applicationFlows[0].stages
    * match stages == '#[_ > 0]'
    * match each stages contains { id: '#uuid', name: '#string', status: 'finished' }

  @Positive
  Scenario: find the flows of the tenant by a CQL query and page through them
    Given path 'entitlement-flows'
    And param query = 'tenantId==' + tenantId
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * assert response.totalRecords >= 1
    * match response.flows == '#[_ > 0]'
    * match each response.flows contains { tenantId: '#(tenantId)' }
    * def flowIds = karate.map(response.flows, f => f.id)
    * match flowIds contains entitleFlowId
    * def total = response.totalRecords

    Given path 'entitlement-flows'
    And param query = 'tenantId==' + tenantId
    And param limit = 1
    And param offset = 0
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.totalRecords == total
    * match response.flows == '#[1]'

  @Positive
  Scenario: find the application flows of the tenant and read one of them with its stages
    Given path 'application-flows'
    And param query = 'tenantId==' + tenantId
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.applicationFlows == '#[_ > 0]'
    * def entitleApplicationFlows = karate.filter(response.applicationFlows, f => f.flowId == entitleFlowId)
    * match entitleApplicationFlows == '#[1]'
    * def applicationFlow = entitleApplicationFlows[0]
    * match applicationFlow.applicationId == applicationId
    * match applicationFlow.type == 'entitle'
    * match applicationFlow.status == 'finished'

    Given path 'application-flows', applicationFlow.id
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.id == applicationFlow.id
    * match response.applicationId == applicationId
    * match response.flowId == entitleFlowId
    * match response.status == 'finished'

    Given path 'application-flows', applicationFlow.id
    And param includeStages = true
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.stages == '#[_ > 0]'
    * def stageNames = karate.map(response.stages, s => s.name)

    Given path 'application-flows', applicationFlow.id, 'stages'
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.totalRecords == stageNames.length
    * match response.stages == '#[' + stageNames.length + ']'
    * match each response.stages contains { id: '#uuid', flowId: '#(applicationFlow.id)', status: 'finished' }
    * def listedStageNames = karate.map(response.stages, s => s.name)
    * match listedStageNames contains only stageNames

    Given path 'application-flows', applicationFlow.id, 'stages', stageNames[0]
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.name == stageNames[0]
    * match response.flowId == applicationFlow.id
    * match response.status == 'finished'

  @Positive
  Scenario: the flow of a revoke request is found next to the entitle flow
    * def revoked = call read(flowSupport + '@submitRevoke') { tenantId: '#(tenantId)', applicationId: '#(applicationId)', masterToken: '#(masterToken)' }
    * def revokeFlow = revoked.flowResponse
    * match revokeFlow.status == 'finished'
    * match revokeFlow.type == 'revoke'
    * match revokeFlow.tenantId == tenantId
    * match revokeFlow.id != entitleFlowId

    Given path 'entitlement-flows', revokeFlow.id
    And param includeStages = true
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.applicationFlows == '#[1]'
    * match response.applicationFlows[0].applicationId == applicationId
    * match response.applicationFlows[0].type == 'revoke'
    * match response.applicationFlows[0].status == 'finished'

    Given path 'entitlement-flows'
    And param query = 'tenantId==' + tenantId
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * def flowIds = karate.map(response.flows, f => f.id)
    * match flowIds contains entitleFlowId
    * match flowIds contains revokeFlow.id
    * def flowTypes = karate.map(response.flows, f => f.type)
    * match flowTypes contains 'entitle'
    * match flowTypes contains 'revoke'
