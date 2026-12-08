Feature: self

  Background:
    * url baseUrl
    * callonce login testUser
    * def testUserHeaders = { 'Content-Type': 'application/json', 'x-okapi-token': '#(okapitoken)', 'Accept': '*/*', 'x-okapi-tenant': '#(testTenant)' }
    * callonce login testAdmin
    * def testAdminHeaders = { 'Content-Type': 'application/json', 'x-okapi-token': '#(okapitoken)', 'Accept': '*/*', 'x-okapi-tenant': '#(testTenant)' }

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
  Scenario: _self ignores a spoofed x-okapi-user-id header and returns the token's user
    # Admin and test user are two different users in the same tenant.
    * configure headers = testAdminHeaders
    Given path 'users-keycloak', '_self'
    When method get
    Then status 200
    * def adminUserId = response.user.id

    * configure headers = testUserHeaders
    Given path 'users-keycloak', '_self'
    When method get
    Then status 200
    * def testUserId = response.user.id
    * match testUserId != adminUserId

    # Valid test-user token, but x-okapi-user-id claims to be the admin.
    # Expected: the user from the token (testUserId). With the bug the admin's data is returned.
    * def spoofedHeaders = karate.merge(testUserHeaders, { 'x-okapi-user-id': adminUserId })
    * configure headers = spoofedHeaders
    Given path 'users-keycloak', '_self'
    When method get
    Then status 200
    * match response.user.id == testUserId
    * match response.user.username == testUser.name
    * match response.permissions.userId == testUserId
