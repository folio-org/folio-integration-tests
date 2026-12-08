@SharedSafe
Feature: mgr-applications - platform applications

  # FAT-29088 / MGRAPPS-130, MGRAPPS-131, MGRAPPS-132
  # Registering platform-scoped applications only stores descriptors: nothing is entitled and no global setting
  # changes, so this feature is safe on shared environments. All names are randomized and everything created is
  # removed in afterScenario.

  Background:
    * url baseUrl
    * configure readTimeout = 3000000
    * def keycloakResponse = callonce read('classpath:common/eureka/keycloak.feature@getKeycloakMasterToken')
    * def masterToken = keycloakResponse.response.access_token
    * configure headers = { 'Authorization': '#("Bearer " + masterToken)', 'X-Okapi-Token': '#(masterToken)' }
    * def suffix = nowMillis() + '-' + uuid().substring(0, 4)

    * def createdAppIds = []
    * configure afterScenario =
      """
      function() {
        // dependents are listed after their dependencies, so delete in reverse order
        var ids = karate.get('createdAppIds');
        for (var i = karate.sizeOf(ids) - 1; i >= 0; i--) {
          karate.call('classpath:eureka/mgr-applications/features/reusable/delete-applications.feature',
            { applicationIds: [ids[i]], masterToken: karate.get('masterToken') });
        }
      }
      """

    # builds an application with one backend module that provides no interface; scope and dependencies are optional
    * def buildApplication =
      """
      function(appName, version, scope, dependencies) {
        var moduleName = 'mod-' + appName;
        var moduleId = moduleName + '-' + version;
        var descriptor = {
          name: appName,
          version: version,
          modules: [ { id: moduleId, name: moduleName, version: version } ],
          moduleDescriptors: [ { id: moduleId, name: moduleName, provides: [] } ]
        };
        if (scope) {
          descriptor.scope = scope;
        }
        if (dependencies) {
          descriptor.dependencies = dependencies;
        }
        return descriptor;
      }
      """

  @Positive
  @MGRAPPS-132
  Scenario: the platform scope of an application is persisted
    * def platformName = 'it-platform-' + suffix
    * def regularName = 'it-regular-' + suffix
    * def platformId = platformName + '-1.0.0'
    * def regularId = regularName + '-1.0.0'

    Given path 'applications'
    And request buildApplication(platformName, '1.0.0', 'platform')
    When method post
    Then status 201
    * karate.appendTo('createdAppIds', platformId)
    And match response.id == platformId
    And match response.scope == 'platform'

    Given path 'applications'
    And request buildApplication(regularName, '1.0.0', 'tenant')
    When method post
    Then status 201
    * karate.appendTo('createdAppIds', regularId)
    And match response.scope == 'tenant'

    # the scope is returned when the application is read back, in a list and with the full descriptor
    Given path 'applications', platformId
    When method get
    Then status 200
    And match response.scope == 'platform'

    Given path 'applications', platformId
    And param full = true
    When method get
    Then status 200
    And match response.scope == 'platform'

    Given path 'applications', regularId
    When method get
    Then status 200
    And match response.scope == 'tenant'

    Given path 'applications'
    And param query = '(name=="' + platformName + '" or name=="' + regularName + '")'
    And param limit = 100
    When method get
    Then status 200
    And match response.totalRecords == 2
    * def listedPlatform = karate.filter(response.applicationDescriptors, function(d) { return d.name == platformName; })
    * def listedRegular = karate.filter(response.applicationDescriptors, function(d) { return d.name == regularName; })
    * match listedPlatform[0].scope == 'platform'
    * match listedRegular[0].scope == 'tenant'

  @Positive
  @MGRAPPS-132
  Scenario: an application without a scope stays a regular application
    * def appName = 'it-noscope-' + suffix
    * def appId = appName + '-1.0.0'

    Given path 'applications'
    And request buildApplication(appName, '1.0.0')
    When method post
    Then status 201
    * karate.appendTo('createdAppIds', appId)

    Given path 'applications', appId
    When method get
    Then status 200
    * def scope = response.scope
    * assert scope == null || scope == 'tenant'

  @Positive
  @MGRAPPS-132
  Scenario: several versions of the same platform application are registered side by side
    * def appName = 'it-platform-' + suffix
    * def appV1 = appName + '-1.0.0'
    * def appV11 = appName + '-1.1.0'
    * def appV2 = appName + '-2.0.0'

    Given path 'applications'
    And request buildApplication(appName, '1.0.0', 'platform')
    When method post
    Then status 201
    * karate.appendTo('createdAppIds', appV1)

    Given path 'applications'
    And request buildApplication(appName, '1.1.0', 'platform')
    When method post
    Then status 201
    * karate.appendTo('createdAppIds', appV11)

    Given path 'applications'
    And request buildApplication(appName, '2.0.0', 'platform')
    When method post
    Then status 201
    * karate.appendTo('createdAppIds', appV2)

    Given path 'applications'
    And param query = '(name=="' + appName + '")'
    And param limit = 100
    When method get
    Then status 200
    And match response.totalRecords == 3
    And match response.applicationDescriptors[*].version contains only ['1.0.0', '1.1.0', '2.0.0']
    And match each response.applicationDescriptors contains { scope: 'platform' }

    # removing one version keeps the others
    Given path 'applications', appName + '-1.1.0'
    When method delete
    Then status 204

    Given path 'applications'
    And param query = '(name=="' + appName + '")'
    And param limit = 100
    When method get
    Then status 200
    And match response.totalRecords == 2
    And match response.applicationDescriptors[*].version contains only ['1.0.0', '2.0.0']

  @Positive
  @MGRAPPS-130
  @MGRAPPS-131
  Scenario: the app-sidecar and app-mgr-services platform applications and an application that depends on app-sidecar are registered
    # The descriptors follow the shape of the platform applications published by MGRAPPS-130 and MGRAPPS-131, with
    # random names so the real platform applications on the environment are never touched.
    * def sidecarName = 'it-app-sidecar-' + suffix
    * def servicesName = 'it-app-mgr-services-' + suffix
    * def consumerName = 'it-sidecar-consumer-' + suffix
    * def sidecarId = sidecarName + '-1.0.0'
    * def servicesId = servicesName + '-1.0.0'
    * def consumerId = consumerName + '-1.0.0'
    * def sidecarDependency = [ { name: '#(sidecarName)', version: '^1.0.0' } ]

    Given path 'applications'
    And request buildApplication(sidecarName, '1.0.0', 'platform')
    When method post
    Then status 201
    * karate.appendTo('createdAppIds', sidecarId)
    And match response.scope == 'platform'

    Given path 'applications'
    And request buildApplication(servicesName, '1.0.0', 'platform', sidecarDependency)
    When method post
    Then status 201
    * karate.appendTo('createdAppIds', servicesId)
    And match response.scope == 'platform'
    And match response.dependencies == '#[1]'
    And match response.dependencies[0] contains { name: '#(sidecarName)', version: '^1.0.0' }

    # a regular application that depends on the sidecar platform application
    Given path 'applications'
    And request buildApplication(consumerName, '1.0.0', 'tenant', sidecarDependency)
    When method post
    Then status 201
    * karate.appendTo('createdAppIds', consumerId)
    And match response.dependencies == '#[1]'
    And match response.dependencies[0] contains { name: '#(sidecarName)', version: '^1.0.0' }

    # the platform application and the application that depends on it are valid together
    # (unlike registration, validate-descriptors does not generate the application id)
    * def sidecarDescriptor = buildApplication(sidecarName, '1.0.0', 'platform')
    * set sidecarDescriptor.id = sidecarId
    * def consumerDescriptor = buildApplication(consumerName, '1.0.0', 'tenant', sidecarDependency)
    * set consumerDescriptor.id = consumerId
    Given path 'applications', 'validate-descriptors'
    And request { applicationDescriptors: [ '#(sidecarDescriptor)', '#(consumerDescriptor)' ] }
    When method post
    Then status 200
    And match response contains only [ '#(sidecarId)', '#(consumerId)' ]
