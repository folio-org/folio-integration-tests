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
    * def registerSupport = 'classpath:eureka/mgr-tenant-entitlements/features/entitle-module-without-provides.feature'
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
