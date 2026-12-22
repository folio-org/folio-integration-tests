Feature: reinstall modules of applications for a tenant (POST /reinstall/applications)

  # POST /reinstall/applications reinstalls all modules of the listed applications.

  Background:
    * url baseUrl
    * configure readTimeout = 300000
    * def keycloakResponse = callonce read('classpath:common/eureka/keycloak.feature@getKeycloakMasterToken')
    * def masterToken = keycloakResponse.response.access_token
    * def flowSupport = 'classpath:eureka/mgr-tenant-entitlements/util/entitlement-flow-support.feature'
    * def support = 'classpath:eureka/mgr-tenant-entitlements/util/entitlement-test-support.feature'

  @Positive
  # No _tenant interface, so no module call. Discovery is needed or the module is dropped.
  Scenario: reinstall an application whose module has discovery and no tenant interface
    * def suffix = nowMillis()
    * def appName = 'it-reinstall-app-' + suffix
    * def moduleName = 'it-reinstall-module-' + suffix
    * def moduleId = moduleName + '-1.0.0'
    * def tenantId = uuid()
    * def tenantName = 'reinst' + suffix

    * call read('classpath:common/eureka/tenant.feature@create') { tenantId: '#(tenantId)', tenantName: '#(tenantName)' }
    * def app = call read(support + '@registerWithInterfaces') { masterToken: '#(masterToken)', applicationName: '#(appName)', version: '1.0.0', moduleName: '#(moduleName)' }
    * def entitled = call read(flowSupport + '@submitEntitle') { tenantId: '#(tenantId)', applicationId: '#(app.applicationId)', masterToken: '#(masterToken)' }
    * match entitled.flowResponse.status == 'finished'

    Given path 'reinstall', 'applications'
    And header Authorization = 'Bearer ' + masterToken
    And header X-Okapi-Token = masterToken
    And request { tenantId: '#(tenantId)', applications: ['#(app.applicationId)'] }
    When method post
    Then status 200
    * match response.entitlements == ['#(moduleId)']
    * match response.errors == []

    * call read(flowSupport + '@submitRevoke') { tenantId: '#(tenantId)', applicationId: '#(app.applicationId)', masterToken: '#(masterToken)' }
    * call read('classpath:common/eureka/tenant.feature@delete') { tenantId: '#(tenantId)' }
    * call read(support + '@deleteApplication') { applicationId: '#(app.applicationId)', masterToken: '#(masterToken)' }

  @Negative
  Scenario: a module with a tenant interface and an unreachable location is reported in errors
    # The tenant interface makes the install call the module at its discovery location, which is a fake host, so the
    # install fails. The application is not entitled: a tenant install during entitlement would fail the same way.
    * def suffix = nowMillis()
    * def appName = 'it-reinstall-fail-app-' + suffix
    * def moduleName = 'it-reinstall-fail-module-' + suffix
    * def moduleId = moduleName + '-1.0.0'
    * def tenantId = uuid()
    * def tenantName = 'reinstfail' + suffix
    * def tenantInterface = [{ id: '_tenant', version: '2.0', handlers: [{ methods: ['POST'], pathPattern: '/_/tenant' }] }]

    * call read('classpath:common/eureka/tenant.feature@create') { tenantId: '#(tenantId)', tenantName: '#(tenantName)' }
    * def app = call read(support + '@registerWithInterfaces') { masterToken: '#(masterToken)', applicationName: '#(appName)', version: '1.0.0', moduleName: '#(moduleName)', provides: '#(tenantInterface)' }

    Given path 'reinstall', 'applications'
    And header Authorization = 'Bearer ' + masterToken
    And header X-Okapi-Token = masterToken
    And request { tenantId: '#(tenantId)', applications: ['#(app.applicationId)'] }
    When method post
    Then status 200
    * match response.entitlements == []
    * def failed = karate.filter(response.errors, e => e.indexOf('Error re-installing module ' + moduleId) >= 0)
    * match failed == '#[1]'

    * call read('classpath:common/eureka/tenant.feature@delete') { tenantId: '#(tenantId)' }
    * call read(support + '@deleteApplication') { applicationId: '#(app.applicationId)', masterToken: '#(masterToken)' }

  @Negative
  Scenario: a module without a discovery entry is dropped silently
    # The reinstall reads the discovery location of every module unconditionally. Without it the application task fails
    # before any install call, the failure is logged on the server, and the response is 200 with no entitlements and no
    # errors.
    * def suffix = nowMillis()
    * def appName = 'it-reinstall-without-discovery-app-' + suffix
    * def moduleName = 'it-reinstall-without-discovery-module-' + suffix
    * def tenantId = uuid()
    * def tenantName = 'reinstnodiscovery' + suffix

    * call read('classpath:common/eureka/tenant.feature@create') { tenantId: '#(tenantId)', tenantName: '#(tenantName)' }
    # registerApplication registers the application and its module but no discovery entry.
    * def app = call read(support + '@registerApplication') { applicationName: '#(appName)', version: '1.0.0', moduleName: '#(moduleName)', masterToken: '#(masterToken)' }

    Given path 'reinstall', 'applications'
    And header Authorization = 'Bearer ' + masterToken
    And header X-Okapi-Token = masterToken
    And request { tenantId: '#(tenantId)', applications: ['#(app.applicationId)'] }
    When method post
    Then status 200
    * match response.entitlements == []
    * match response.errors == []

    * call read('classpath:common/eureka/tenant.feature@delete') { tenantId: '#(tenantId)' }
    * call read(support + '@deleteApplication') { applicationId: '#(app.applicationId)', masterToken: '#(masterToken)' }

  @Negative
  Scenario: an unknown tenant id is dropped silently
    # The tenant lookup fails inside the application task, so the failure is logged on the server and the response is 200
    # with no entitlements and no errors. The tenant is not created.
    * def suffix = nowMillis()
    * def appName = 'it-reinstall-notenant-app-' + suffix
    * def moduleName = 'it-reinstall-notenant-module-' + suffix
    * def tenantId = uuid()

    * def app = call read(support + '@registerWithInterfaces') { masterToken: '#(masterToken)', applicationName: '#(appName)', version: '1.0.0', moduleName: '#(moduleName)' }

    Given path 'reinstall', 'applications'
    And header Authorization = 'Bearer ' + masterToken
    And header X-Okapi-Token = masterToken
    And request { tenantId: '#(tenantId)', applications: ['#(app.applicationId)'] }
    When method post
    Then status 200
    * match response.entitlements == []
    * match response.errors == []

    * call read(support + '@deleteApplication') { applicationId: '#(app.applicationId)', masterToken: '#(masterToken)' }

  @Negative
  Scenario: an unknown application id is rejected
    * def suffix = nowMillis()
    * def unknownAppId = 'it-reinstall-unknown-' + suffix + '-1.0.0'
    * def tenantId = uuid()

    Given path 'reinstall', 'applications'
    And header Authorization = 'Bearer ' + masterToken
    And header X-Okapi-Token = masterToken
    And request { tenantId: '#(tenantId)', applications: ['#(unknownAppId)'] }
    When method post
    Then status 400
    * match response.errors[0].code == 'validation_error'
    * match response.errors[0].message contains 'Applications not found by the given ids'

  @Negative
  Scenario: a request without tenantId is rejected
    Given path 'reinstall', 'applications'
    And header Authorization = 'Bearer ' + masterToken
    And header X-Okapi-Token = masterToken
    And request { applications: ['it-reinstall-no-tenant-1.0.0'] }
    When method post
    Then status 400

  @Negative
  Scenario: an empty applications list is rejected
    Given path 'reinstall', 'applications'
    And header Authorization = 'Bearer ' + masterToken
    And header X-Okapi-Token = masterToken
    And request { tenantId: '#(uuid())', applications: [] }
    When method post
    Then status 400
