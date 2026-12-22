Feature: self

  Background:
    * url baseUrl
    * callonce login testUser
    * def testUserHeaders = { 'Content-Type': 'application/json', 'x-okapi-token': '#(okapitoken)', 'Accept': '*/*', 'x-okapi-tenant': '#(testTenant)' }

  @Negative
  Scenario: unauthenticated request to _self returns 401
    Given path 'users-keycloak', '_self'
    And header x-okapi-tenant = testTenant
    And header x-okapi-user-id = 'e8f3d8b2-1c4a-4f7e-9b6d-2a5c0e1f3d8a'
    When method get
    Then status 401

  @Positive
  Scenario: authenticated request to _self returns current user
    * configure headers = testUserHeaders
    Given path 'users-keycloak', '_self'
    When method get
    Then status 200
    * match response.user != null
    * match response.user.active == true
    * def selfUserId = response.user.id
    * match response.permissions.userId == selfUserId

  @Negative @Security
  Scenario: _self ignores a forged x-okapi-user-id and returns the caller's own record
    # Capability assignment rejects an empty list, so give each user one harmless permission.
    * def spoofTestPermissions = [ { name: 'users.item.get' } ]

    * def victim = { tenant: '#(testTenant)', name: '#("self-spoof-victim-" + uuid())', password: 'VictimPassword123!' }
    * def victimSetup = call read('classpath:common/eureka/create-additional-user.feature') { testUser: '#(victim)', userPermissions: '#(spoofTestPermissions)' }
    * def victimId = victimSetup.userId

    * def attacker = { tenant: '#(testTenant)', name: '#("self-spoof-attacker-" + uuid())', password: 'AttackerPassword123!' }
    * def attackerSetup = call read('classpath:common/eureka/create-additional-user.feature') { testUser: '#(attacker)', userPermissions: '#(spoofTestPermissions)' }
    * def attackerId = attackerSetup.userId

    # The attacker authenticates with their own legitimate credentials.
    * call login attacker

    # Attack: the attacker's own valid token plus a forged x-okapi-user-id naming the victim.
    Given path 'users-keycloak', '_self'
    And headers { 'Content-Type': 'application/json', 'x-okapi-tenant': '#(testTenant)', 'x-okapi-token': '#(okapitoken)', 'x-okapi-user-id': '#(victimId)' }
    When method get
    Then status 200
    * match response.user.id == attackerId
    * match response.user.personal.lastName contains attacker.name
