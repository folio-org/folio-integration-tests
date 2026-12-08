Feature: verify POST /authn/update cannot change another user's password anonymously

  # Reproduces a security defect: in mod-login-keycloak the /authn/update descriptor entry has
  # permissionsRequired [] (public), and KeycloakService.updateCredentials never verifies the caller
  # nor the supplied current password before resetting the password with the Keycloak admin token.
  # Expected (secure) behavior: an unauthenticated request with a WRONG current password is
  # rejected and the victim's password is unchanged.
  # Confirmed on folio-etesting-snapshot (2026-12-08): the request returns 204 and the attacker's
  # new password logs in as the victim. Until the defect is fixed these scenarios FAIL, and the
  # failure message reports both facts (the update's status and whether the takeover login
  # succeeded) together, since both are captured before either is asserted.

  Background:
    * url baseUrl
    * configure cookies = null
    # Capability assignment rejects an empty list, so give the victim one harmless permission.
    * def victimPermissions = [ { name: 'login.password-reset-action.get' } ]

  @Negative @Security
  Scenario: anonymous request with a wrong current password must not change another user's password
    * def victim = { tenant: '#(testTenant)', name: '#("update-victim-" + uuid())', password: 'VictimPassword123!' }
    * def victimSetup = call read('classpath:common/eureka/create-additional-user.feature') { testUser: '#(victim)', userPermissions: '#(victimPermissions)' }
    * def attackerPassword = 'AttackerPassword123!'

    # Sanity: the victim can log in with the original password.
    * def victimLogin = call loginWithExpiry { username: '#(victim.name)', password: '#(victim.password)' }
    And match victimLogin.loginStatus == 201

    # Attack: no x-okapi-token, no cookie, wrong current password. Only the tenant header is sent.
    Given path 'authn', 'update'
    And headers { 'Content-Type': 'application/json', 'x-okapi-tenant': '#(testTenant)' }
    And request { username: '#(victim.name)', password: 'definitely-not-the-current-password', newPassword: '#(attackerPassword)' }
    When method post
    * def updateStatus = responseStatus

    # Capture the takeover proof BEFORE asserting anything, so a failure report always shows both facts.
    * def attackerLogin = call loginWithExpiry { username: '#(victim.name)', password: '#(attackerPassword)' }
    * def takeoverSucceeded = attackerLogin.loginStatus == 201

    # Single combined result. Secure: updateRejected true AND takeoverSucceeded false.
    # Vulnerable (current state): updateRejected false (status 204) AND takeoverSucceeded true.
    * def updateRejected = updateStatus == 400 || updateStatus == 401 || updateStatus == 403
    * def result = { updateStatus: '#(updateStatus)', updateRejected: '#(updateRejected)', takeoverSucceeded: '#(takeoverSucceeded)' }
    * print 'authn/update anonymous wrong-password attack result:', result
    And match result == { updateStatus: '#number', updateRejected: true, takeoverSucceeded: false }

    # The victim's original password must still work (restores state regardless of the above).
    * def victimLoginAfter = call loginWithExpiry { username: '#(victim.name)', password: '#(victim.password)' }
    And match victimLoginAfter.loginStatus == 201

  @Negative @Security
  Scenario: anonymous request addressing the victim by userId must not change the password
    * def victim = { tenant: '#(testTenant)', name: '#("update-victim-" + uuid())', password: 'VictimPassword123!' }
    * def victimSetup = call read('classpath:common/eureka/create-additional-user.feature') { testUser: '#(victim)', userPermissions: '#(victimPermissions)' }
    * def victimId = victimSetup.userId
    * def attackerPassword = 'AttackerPassword123!'

    Given path 'authn', 'update'
    And headers { 'Content-Type': 'application/json', 'x-okapi-tenant': '#(testTenant)' }
    And request { username: '#(victim.name)', userId: '#(victimId)', password: 'wrong', newPassword: '#(attackerPassword)' }
    When method post
    * def updateStatus = responseStatus

    * def attackerLogin = call loginWithExpiry { username: '#(victim.name)', password: '#(attackerPassword)' }
    * def takeoverSucceeded = attackerLogin.loginStatus == 201

    * def updateRejected = updateStatus == 400 || updateStatus == 401 || updateStatus == 403
    * def result = { updateStatus: '#(updateStatus)', updateRejected: '#(updateRejected)', takeoverSucceeded: '#(takeoverSucceeded)' }
    * print 'authn/update anonymous userId-addressed attack result:', result
    And match result == { updateStatus: '#number', updateRejected: true, takeoverSucceeded: false }

    * def victimLoginAfter = call loginWithExpiry { username: '#(victim.name)', password: '#(victim.password)' }
    And match victimLoginAfter.loginStatus == 201
