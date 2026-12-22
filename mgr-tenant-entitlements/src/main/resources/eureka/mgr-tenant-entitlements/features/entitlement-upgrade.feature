Feature: upgrade entitled application of a tenant (PUT /entitlements)

  # PUT /entitlements upgrades an application the tenant is already entitled to. It always runs with ignoreErrors=true.
  # async=true returns a flowId that is polled to a terminal state; without async the request is processed inline.
  # Each scenario creates its own tenant and applications, so scenarios do not depend on each other.

  Background:
    * url baseUrl
    * configure readTimeout = 3000000
    * def keycloakResponse = callonce read('classpath:common/eureka/keycloak.feature@getKeycloakMasterToken')
    * def masterToken = keycloakResponse.response.access_token
    * def flowSupport = 'classpath:eureka/mgr-tenant-entitlements/util/entitlement-flow-support.feature'
    * def registerSupport = 'classpath:eureka/mgr-tenant-entitlements/util/entitlement-test-support.feature'
    * def support = 'classpath:eureka/mgr-tenant-entitlements/util/entitlement-test-support.feature'
    * def v1 = '1.0.0'
    * def v2 = '2.0.0'

  @Positive
  Scenario: upgrade with async=true returns a flow that finishes and the new version is entitled
    * def suffix = nowMillis()
    * def appName = 'it-upgrade-async-app-' + suffix
    * def moduleName = 'it-upgrade-async-module-' + suffix
    * def tenantId = uuid()
    * def tenantName = 'upgasync' + suffix

    * call read('classpath:common/eureka/tenant.feature@create') { tenantId: '#(tenantId)', tenantName: '#(tenantName)' }
    * def registeredV1 = call read(registerSupport + '@registerApplication') { applicationName: '#(appName)', version: '#(v1)', moduleName: '#(moduleName)', masterToken: '#(masterToken)' }
    * def registeredV2 = call read(registerSupport + '@registerApplication') { applicationName: '#(appName)', version: '#(v2)', moduleName: '#(moduleName)', masterToken: '#(masterToken)' }
    * def appIdV1 = registeredV1.applicationId
    * def appIdV2 = registeredV2.applicationId

    * def entitled = call read(flowSupport + '@submitEntitle') { tenantId: '#(tenantId)', applicationId: '#(appIdV1)', masterToken: '#(masterToken)' }
    * match entitled.flowResponse.status == 'finished'

    # The async upgrade returns a flow identifier and the flow is polled until it reaches a terminal state.
    * def upgraded = call read(flowSupport + '@submitUpgrade') { tenantId: '#(tenantId)', applicationId: '#(appIdV2)', masterToken: '#(masterToken)' }
    * match upgraded.flowResponse.status == 'finished'

    Given path 'entitlements'
    And param query = 'tenantId==' + tenantId
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.totalRecords == 1
    * match karate.map(response.entitlements, e => e.applicationId) == ['#(appIdV2)']

    * call read(flowSupport + '@submitRevoke') { tenantId: '#(tenantId)', applicationId: '#(appIdV2)', masterToken: '#(masterToken)' }
    * call read('classpath:common/eureka/tenant.feature@delete') { tenantId: '#(tenantId)' }
    * call read(registerSupport + '@deleteApplication') { applicationId: '#(appIdV1)', masterToken: '#(masterToken)' }
    * call read(registerSupport + '@deleteApplication') { applicationId: '#(appIdV2)', masterToken: '#(masterToken)' }

  @Positive
  Scenario: upgrade without async is processed inline and returns the upgraded entitlement
    * def suffix = nowMillis()
    * def appName = 'it-upgrade-sync-app-' + suffix
    * def moduleName = 'it-upgrade-sync-module-' + suffix
    * def tenantId = uuid()
    * def tenantName = 'upgsync' + suffix

    * call read('classpath:common/eureka/tenant.feature@create') { tenantId: '#(tenantId)', tenantName: '#(tenantName)' }
    * def registeredV1 = call read(registerSupport + '@registerApplication') { applicationName: '#(appName)', version: '#(v1)', moduleName: '#(moduleName)', masterToken: '#(masterToken)' }
    * def registeredV2 = call read(registerSupport + '@registerApplication') { applicationName: '#(appName)', version: '#(v2)', moduleName: '#(moduleName)', masterToken: '#(masterToken)' }
    * def appIdV1 = registeredV1.applicationId
    * def appIdV2 = registeredV2.applicationId

    * def entitled = call read(flowSupport + '@submitEntitle') { tenantId: '#(tenantId)', applicationId: '#(appIdV1)', masterToken: '#(masterToken)' }
    * match entitled.flowResponse.status == 'finished'

    Given path 'entitlements'
    And header Authorization = 'Bearer ' + masterToken
    And header X-Okapi-Token = masterToken
    And request { tenantId: '#(tenantId)', applications: ['#(appIdV2)'] }
    When method put
    Then status 200
    * match karate.map(response.entitlements, e => e.applicationId) == ['#(appIdV2)']

    Given path 'entitlements'
    And param query = 'tenantId==' + tenantId
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match karate.map(response.entitlements, e => e.applicationId) == ['#(appIdV2)']

    * call read(flowSupport + '@submitRevoke') { tenantId: '#(tenantId)', applicationId: '#(appIdV2)', masterToken: '#(masterToken)' }
    * call read('classpath:common/eureka/tenant.feature@delete') { tenantId: '#(tenantId)' }
    * call read(registerSupport + '@deleteApplication') { applicationId: '#(appIdV1)', masterToken: '#(masterToken)' }
    * call read(registerSupport + '@deleteApplication') { applicationId: '#(appIdV2)', masterToken: '#(masterToken)' }

  @Negative
  Scenario: reject an upgrade to a lower version of the entitled application
    * def suffix = nowMillis()
    * def appName = 'it-upgrade-lower-app-' + suffix
    * def moduleName = 'it-upgrade-lower-module-' + suffix
    * def tenantId = uuid()
    * def tenantName = 'upglower' + suffix

    * call read('classpath:common/eureka/tenant.feature@create') { tenantId: '#(tenantId)', tenantName: '#(tenantName)' }
    * def registeredV1 = call read(registerSupport + '@registerApplication') { applicationName: '#(appName)', version: '#(v1)', moduleName: '#(moduleName)', masterToken: '#(masterToken)' }
    * def registeredV2 = call read(registerSupport + '@registerApplication') { applicationName: '#(appName)', version: '#(v2)', moduleName: '#(moduleName)', masterToken: '#(masterToken)' }
    * def appIdV1 = registeredV1.applicationId
    * def appIdV2 = registeredV2.applicationId

    # The tenant is entitled to the higher version, so the lower version must be rejected.
    * def entitled = call read(flowSupport + '@submitEntitle') { tenantId: '#(tenantId)', applicationId: '#(appIdV2)', masterToken: '#(masterToken)' }
    * match entitled.flowResponse.status == 'finished'

    Given path 'entitlements'
    And header Authorization = 'Bearer ' + masterToken
    And header X-Okapi-Token = masterToken
    And request { tenantId: '#(tenantId)', applications: ['#(appIdV1)'] }
    When method put
    Then status 400
    # A failing flow stage is reported with the flow-level code service_error. The validation message is carried by the
    # failed stage parameters, not by errors[0].message.
    * match response.errors[0].code == 'service_error'
    * match response.errors[0].message contains "finished with status: FAILED"
    * def validationErrors = karate.filter(response.errors[0].parameters, p => p.value.indexOf('Invalid applications provided for upgrade') >= 0)
    * match validationErrors == '#[1]'

    * call read(flowSupport + '@submitRevoke') { tenantId: '#(tenantId)', applicationId: '#(appIdV2)', masterToken: '#(masterToken)' }
    * call read('classpath:common/eureka/tenant.feature@delete') { tenantId: '#(tenantId)' }
    * call read(registerSupport + '@deleteApplication') { applicationId: '#(appIdV1)', masterToken: '#(masterToken)' }
    * call read(registerSupport + '@deleteApplication') { applicationId: '#(appIdV2)', masterToken: '#(masterToken)' }

  @Negative
  Scenario: reject an upgrade of an application the tenant is not entitled to
    * def suffix = nowMillis()
    * def appName = 'it-upgrade-notent-app-' + suffix
    * def otherAppName = 'it-upgrade-notent-other-' + suffix
    * def moduleName = 'it-upgrade-notent-module-' + suffix
    * def otherModuleName = 'it-upgrade-notent-other-module-' + suffix
    * def tenantId = uuid()
    * def tenantName = 'upgnotent' + suffix

    * call read('classpath:common/eureka/tenant.feature@create') { tenantId: '#(tenantId)', tenantName: '#(tenantName)' }
    * def registeredV1 = call read(registerSupport + '@registerApplication') { applicationName: '#(appName)', version: '#(v1)', moduleName: '#(moduleName)', masterToken: '#(masterToken)' }
    * def registeredV2 = call read(registerSupport + '@registerApplication') { applicationName: '#(appName)', version: '#(v2)', moduleName: '#(moduleName)', masterToken: '#(masterToken)' }
    * def registeredOther = call read(registerSupport + '@registerApplication') { applicationName: '#(otherAppName)', version: '#(v2)', moduleName: '#(otherModuleName)', masterToken: '#(masterToken)' }
    * def appIdV1 = registeredV1.applicationId
    * def appIdV2 = registeredV2.applicationId
    * def otherAppId = registeredOther.applicationId

    * def entitled = call read(flowSupport + '@submitEntitle') { tenantId: '#(tenantId)', applicationId: '#(appIdV1)', masterToken: '#(masterToken)' }
    * match entitled.flowResponse.status == 'finished'

    # The tenant is entitled to appName only; upgrading a different application must not succeed.
    Given path 'entitlements'
    And header Authorization = 'Bearer ' + masterToken
    And header X-Okapi-Token = masterToken
    And request { tenantId: '#(tenantId)', applications: ['#(otherAppId)'] }
    When method put
    Then status 400
    * match response.errors[0].code == 'service_error'
    * def validationErrors = karate.filter(response.errors[0].parameters, p => p.value.indexOf('Invalid applications provided for upgrade') >= 0)
    * match validationErrors == '#[1]'

    * call read(flowSupport + '@submitRevoke') { tenantId: '#(tenantId)', applicationId: '#(appIdV1)', masterToken: '#(masterToken)' }
    * call read('classpath:common/eureka/tenant.feature@delete') { tenantId: '#(tenantId)' }
    * call read(registerSupport + '@deleteApplication') { applicationId: '#(appIdV1)', masterToken: '#(masterToken)' }
    * call read(registerSupport + '@deleteApplication') { applicationId: '#(appIdV2)', masterToken: '#(masterToken)' }
    * call read(registerSupport + '@deleteApplication') { applicationId: '#(otherAppId)', masterToken: '#(masterToken)' }

  @Negative
  Scenario: reject an upgrade request without tenantId
    * def suffix = nowMillis()
    * def appName = 'it-upgrade-badbody-app-' + suffix
    * def moduleName = 'it-upgrade-badbody-module-' + suffix
    * def registeredV2 = call read(registerSupport + '@registerApplication') { applicationName: '#(appName)', version: '#(v2)', moduleName: '#(moduleName)', masterToken: '#(masterToken)' }
    * def appIdV2 = registeredV2.applicationId

    Given path 'entitlements'
    And header Authorization = 'Bearer ' + masterToken
    And header X-Okapi-Token = masterToken
    And request { applications: ['#(appIdV2)'] }
    When method put
    Then status 400

    * call read(registerSupport + '@deleteApplication') { applicationId: '#(appIdV2)', masterToken: '#(masterToken)' }

  # Dependents: a tenant upgrade combines the descriptor of the new version with the descriptors of every other entitled
  # application and checks that each required interface is still provided. A dependent that requires an interface
  # therefore blocks an upgrade that drops it. The request fails, the previous version stays entitled, and the dependent
  # is not changed.

  @Positive
  Scenario: upgrade a provider to a version that still provides the required interface keeps its dependent entitled
    * def suffix = nowMillis()
    * def providerName = 'it-dep-provider-' + suffix
    * def providerModule = 'it-dep-provider-mod-' + suffix
    * def dependentName = 'it-dep-dependent-' + suffix
    * def dependentModule = 'it-dep-dependent-mod-' + suffix
    * def apiId = 'it-dep-api-' + suffix
    * def tenantId = uuid()
    * def tenantName = 'depup' + suffix

    * call read('classpath:common/eureka/tenant.feature@create') { tenantId: '#(tenantId)', tenantName: '#(tenantName)' }

    # Both provider versions provide api 1.0, which is the interface the dependent requires.
    * def providesApi = [{ id: '#(apiId)', version: '1.0', handlers: [{ methods: ['GET'], pathPattern: '#("/" + providerModule + "/{id}")' }] }]
    * def requiresApi = [{ id: '#(apiId)', version: '1.0' }]
    # Entitlement resolves required interfaces only through the app-level dependencies of the entitled application, so
    # the dependent declares its provider. Upgrade checks the interfaces of all entitled applications.
    * def dependsOnProvider = [{ name: '#(providerName)', version: '^1.0.0' }]

    * def provider1 = call read(support + '@registerWithInterfaces') { masterToken: '#(masterToken)', applicationName: '#(providerName)', version: '#(v1)', moduleName: '#(providerModule)', provides: '#(providesApi)' }
    * def provider2 = call read(support + '@registerWithInterfaces') { masterToken: '#(masterToken)', applicationName: '#(providerName)', version: '#(v2)', moduleName: '#(providerModule)', provides: '#(providesApi)' }
    * def dependent = call read(support + '@registerWithInterfaces') { masterToken: '#(masterToken)', applicationName: '#(dependentName)', version: '#(v1)', moduleName: '#(dependentModule)', requires: '#(requiresApi)', dependencies: '#(dependsOnProvider)' }

    # The provider must be entitled before its dependent, so the dependent's required interface is satisfied.
    * def e1 = call read(flowSupport + '@submitEntitle') { tenantId: '#(tenantId)', applicationId: '#(provider1.applicationId)', masterToken: '#(masterToken)' }
    * match e1.flowResponse.status == 'finished'
    * def e2 = call read(flowSupport + '@submitEntitle') { tenantId: '#(tenantId)', applicationId: '#(dependent.applicationId)', masterToken: '#(masterToken)' }
    * match e2.flowResponse.status == 'finished'

    * def up = call read(flowSupport + '@submitUpgrade') { tenantId: '#(tenantId)', applicationId: '#(provider2.applicationId)', masterToken: '#(masterToken)' }
    * match up.flowResponse.status == 'finished'

    Given path 'entitlements'
    And param query = 'tenantId==' + tenantId
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.totalRecords == 2
    * match karate.map(response.entitlements, e => e.applicationId) contains only ['#(provider2.applicationId)', '#(dependent.applicationId)']

    * call read(flowSupport + '@submitRevoke') { tenantId: '#(tenantId)', applicationId: '#(dependent.applicationId)', masterToken: '#(masterToken)' }
    * call read(flowSupport + '@submitRevoke') { tenantId: '#(tenantId)', applicationId: '#(provider2.applicationId)', masterToken: '#(masterToken)' }
    * call read('classpath:common/eureka/tenant.feature@delete') { tenantId: '#(tenantId)' }
    * call read(registerSupport + '@deleteApplication') { applicationId: '#(provider1.applicationId)', masterToken: '#(masterToken)' }
    * call read(registerSupport + '@deleteApplication') { applicationId: '#(provider2.applicationId)', masterToken: '#(masterToken)' }
    * call read(registerSupport + '@deleteApplication') { applicationId: '#(dependent.applicationId)', masterToken: '#(masterToken)' }

  @Negative
  Scenario: upgrade of a provider that drops the interface its dependent requires is rejected and nothing changes
    * def suffix = nowMillis()
    * def providerName = 'it-dep-drop-provider-' + suffix
    * def providerModule = 'it-dep-drop-provider-mod-' + suffix
    * def dependentName = 'it-dep-drop-dependent-' + suffix
    * def dependentModule = 'it-dep-drop-dependent-mod-' + suffix
    * def apiId = 'it-dep-drop-api-' + suffix
    * def otherApiId = 'it-dep-drop-other-api-' + suffix
    * def tenantId = uuid()
    * def tenantName = 'depdrop' + suffix

    * call read('classpath:common/eureka/tenant.feature@create') { tenantId: '#(tenantId)', tenantName: '#(tenantName)' }

    # v2 of the provider drops api and provides only otherApi, which the dependent does not require.
    * def providesApi = [{ id: '#(apiId)', version: '1.0', handlers: [{ methods: ['GET'], pathPattern: '#("/" + providerModule + "/{id}")' }] }]
    * def providesOtherApi = [{ id: '#(otherApiId)', version: '1.0', handlers: [{ methods: ['GET'], pathPattern: '#("/" + providerModule + "/{id}")' }] }]
    * def requiresApi = [{ id: '#(apiId)', version: '1.0' }]
    # Entitlement resolves required interfaces only through the app-level dependencies of the entitled application, so
    # the dependent declares its provider. Upgrade checks the interfaces of all entitled applications.
    * def dependsOnProvider = [{ name: '#(providerName)', version: '^1.0.0' }]

    * def provider1 = call read(support + '@registerWithInterfaces') { masterToken: '#(masterToken)', applicationName: '#(providerName)', version: '#(v1)', moduleName: '#(providerModule)', provides: '#(providesApi)' }
    * def provider2 = call read(support + '@registerWithInterfaces') { masterToken: '#(masterToken)', applicationName: '#(providerName)', version: '#(v2)', moduleName: '#(providerModule)', provides: '#(providesOtherApi)' }
    * def dependent = call read(support + '@registerWithInterfaces') { masterToken: '#(masterToken)', applicationName: '#(dependentName)', version: '#(v1)', moduleName: '#(dependentModule)', requires: '#(requiresApi)', dependencies: '#(dependsOnProvider)' }

    * def e1 = call read(flowSupport + '@submitEntitle') { tenantId: '#(tenantId)', applicationId: '#(provider1.applicationId)', masterToken: '#(masterToken)' }
    * match e1.flowResponse.status == 'finished'
    * def e2 = call read(flowSupport + '@submitEntitle') { tenantId: '#(tenantId)', applicationId: '#(dependent.applicationId)', masterToken: '#(masterToken)' }
    * match e2.flowResponse.status == 'finished'

    # Synchronous upgrade: the interface integrity stage fails and the request is rejected.
    Given path 'entitlements'
    And header Authorization = 'Bearer ' + masterToken
    And header X-Okapi-Token = masterToken
    And request { tenantId: '#(tenantId)', applications: ['#(provider2.applicationId)'] }
    When method put
    Then status 400
    # A failing flow stage is reported with the flow-level code service_error. The reason is carried by the stage
    # parameters, not by errors[0].message.
    * match response.errors[0].code == 'service_error'
    * def missing = karate.filter(response.errors[0].parameters, p => p.value.indexOf('Missing interfaces found') >= 0)
    * match missing == '#[1]'

    # The previous version is still entitled and the dependent is untouched.
    Given path 'entitlements'
    And param query = 'tenantId==' + tenantId
    And header Authorization = 'Bearer ' + masterToken
    When method get
    Then status 200
    * match response.totalRecords == 2
    * match karate.map(response.entitlements, e => e.applicationId) contains only ['#(provider1.applicationId)', '#(dependent.applicationId)']

    * call read(flowSupport + '@submitRevoke') { tenantId: '#(tenantId)', applicationId: '#(dependent.applicationId)', masterToken: '#(masterToken)' }
    * call read(flowSupport + '@submitRevoke') { tenantId: '#(tenantId)', applicationId: '#(provider1.applicationId)', masterToken: '#(masterToken)' }
    * call read('classpath:common/eureka/tenant.feature@delete') { tenantId: '#(tenantId)' }
    * call read(registerSupport + '@deleteApplication') { applicationId: '#(provider1.applicationId)', masterToken: '#(masterToken)' }
    * call read(registerSupport + '@deleteApplication') { applicationId: '#(provider2.applicationId)', masterToken: '#(masterToken)' }
    * call read(registerSupport + '@deleteApplication') { applicationId: '#(dependent.applicationId)', masterToken: '#(masterToken)' }
