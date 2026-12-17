@ignore
Feature: Create request permission users
  # returns: userWithoutRequestPermission, userWithoutCancellationReasonPermission
  # Each user has every permission the Request record types and Users with open transactions need, except one

  Background:
    * url baseUrl

  Scenario: Create request permission users
    # The caller's JSON headers would override the form content type of the Keycloak token call in create-additional-user
    * configure headers = null
    * table entityTypePermissions
      | name                                                     |
      | 'fqm.entityTypes.collection.get'                         |
      | 'fqm.entityTypes.item.get'                               |
      | 'fqm.query.sync.get'                                     |
      | 'accounts.collection.get'                                |
      | 'circulation.loans.collection.get'                       |
      | 'inventory-storage.classification-types.collection.get'  |
      | 'inventory-storage.contributor-name-types.collection.get' |
      | 'inventory-storage.contributor-types.collection.get'     |
      | 'inventory-storage.holdings.item.get'                    |
      | 'inventory-storage.instance-formats.collection.get'      |
      | 'inventory-storage.instances.item.get'                   |
      | 'inventory-storage.items.item.get'                       |
      | 'inventory-storage.locations.collection.get'             |
      | 'inventory-storage.material-types.collection.get'        |
      | 'inventory-storage.nature-of-content-terms.collection.get' |
      | 'inventory-storage.service-points.collection.get'        |
      | 'inventory-storage.statistical-code-types.collection.get' |
      | 'inventory-storage.statistical-codes.collection.get'     |
      | 'patron-blocks.automated-patron-blocks.collection.get'   |
      | 'usergroups.collection.get'                              |
      | 'users.collection.get'                                   |
      | 'users.item.get'                                         |
    * def permissionsWithoutRequest = karate.append(entityTypePermissions, [{ name: 'circulation-storage.cancellation-reasons.collection.get' }])
    * def permissionsWithoutCancellationReason = karate.append(entityTypePermissions, [{ name: 'circulation-storage.requests.collection.get' }])
    * def suffix = random_string().toLowerCase()

    * def noRequestName = 'fqm-no-request-' + suffix
    * def userWithoutRequestPermission = { tenant: '#(testTenant)', name: '#(noRequestName)', password: '#(generatePassword(noRequestName))' }
    * def v = call read('classpath:common/eureka/create-additional-user.feature') { testUser: '#(userWithoutRequestPermission)', userPermissions: '#(permissionsWithoutRequest)' }

    * def noCancellationReasonName = 'fqm-no-cancel-reason-' + suffix
    * def userWithoutCancellationReasonPermission = { tenant: '#(testTenant)', name: '#(noCancellationReasonName)', password: '#(generatePassword(noCancellationReasonName))' }
    * def v = call read('classpath:common/eureka/create-additional-user.feature') { testUser: '#(userWithoutCancellationReasonPermission)', userPermissions: '#(permissionsWithoutCancellationReason)' }

    # Both users can sign in, so the permission cases test permissions and not credentials
    * def noRequestLogin = call login userWithoutRequestPermission
    * match noRequestLogin.okapitoken == '#string'
    * def noCancellationReasonLogin = call login userWithoutCancellationReasonPermission
    * match noCancellationReasonLogin.okapitoken == '#string'
