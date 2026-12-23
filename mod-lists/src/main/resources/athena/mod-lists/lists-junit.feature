Feature: mod-lists integration tests

  Background:
    * url baseUrl
    * table modules
      | name                        |
      | 'mod-data-import'           |
      | 'mod-di-converter-storage'  |
      | 'mod-inventory'             |
      | 'mod-source-record-manager' |
      | 'mod-login'                 |
      | 'mod-permissions'           |
      | 'mod-users'                 |
      | 'mod-circulation-storage'   |
      | 'mod-fqm-manager'           |
      | 'mod-lists'                 |
      | 'mod-entities-links'        |
      | 'mod-inventory-storage'     |
      | 'mod-source-record-storage' |
      | 'mod-tags'                  |

    * table userPermissions
      | name                                                            |
      | 'change-manager.jobExecutions.children.collection.get'          |
      | 'converter-storage.actionprofile.post'                          |
      | 'converter-storage.jobprofile.post'                             |
      | 'converter-storage.mappingprofile.post'                         |
      | 'converter-storage.matchprofile.post'                           |
      | 'data-import.upload.file.post'                                  |
      | 'data-import.assembleStorageFile.post'                          |
      | 'data-import.uploadDefinitions.item.get'                        |
      | 'data-import.uploadDefinitions.processFiles.item.post'          |
      | 'data-import.uploadUrl.item.get'                                |
      | 'data-import.uploaddefinitions.post'                            |
      | 'inventory-storage.authorities.collection.get'                  |
      | 'inventory-storage.authorities.item.delete'                     |
      | 'inventory-storage.authority-source-files.collection.get'       |
      | 'inventory-storage.authority-source-files.item.post'            |
      | 'inventory.instances.item.post'                                 |
      | 'metadata-provider.jobExecutions.collection.get'                |
      | 'accounts.collection.get'                                       |
      | 'actual-cost-record-storage.actual-cost-records.collection.get' |
      | 'acquisitions-units.units.collection.get'                       |
      | 'anonymize-storage-requests.post'                               |
      | 'circulation-storage.cancellation-reasons.collection.get'       |
      | 'circulation-storage.cancellation-reasons.item.post'            |
      | 'circulation-storage.loan-policies.collection.get'              |
      | 'circulation-storage.requests.collection.get'                   |
      | 'circulation-storage.requests.item.post'                        |
      | 'circulation.loans.collection.get'                              |
      | 'departments.collection.get'                                    |
      | 'finance.exchange-rate.item.get'                                |
      | 'fqm.entityTypes.collection.get'                                |
      | 'fqm.entityTypes.item.columnValues.get'                         |
      | 'fqm.entityTypes.item.get'                                      |
      | 'inventory-storage.alternative-title-types.collection.get'      |
      | 'inventory-storage.call-number-types.collection.get'            |
      | 'inventory-storage.classification-types.collection.get'         |
      | 'inventory-storage.contributor-name-types.collection.get'       |
      | 'inventory-storage.contributor-types.collection.get'            |
      | 'inventory-storage.holdings-sources.item.post'                  |
      | 'inventory-storage.holdings-types.collection.get'               |
      | 'inventory-storage.holdings.item.get'                           |
      | 'inventory-storage.holdings.item.post'                          |
      | 'inventory-storage.instance-date-types.collection.get'          |
      | 'inventory-storage.instance-formats.collection.get'             |
      | 'inventory-storage.instance-note-types.collection.get'          |
      | 'inventory-storage.instance-statuses.collection.get'            |
      | 'inventory-storage.instance-types.collection.get'               |
      | 'inventory-storage.instance-types.item.post'                    |
      | 'inventory-storage.instances.item.get'                          |
      | 'inventory-storage.instances.item.post'                         |
      | 'inventory-storage.item-damaged-statuses.collection.get'        |
      | 'inventory-storage.item-note-types.collection.get'              |
      | 'inventory-storage.items.item.get'                              |
      | 'inventory-storage.items.item.post'                             |
      | 'inventory-storage.loan-types.collection.get'                   |
      | 'inventory-storage.loan-types.item.post'                        |
      | 'inventory-storage.location-units.campuses.item.post'           |
      | 'inventory-storage.location-units.institutions.item.post'       |
      | 'inventory-storage.location-units.libraries.collection.get'     |
      | 'inventory-storage.location-units.libraries.item.post'          |
      | 'inventory-storage.locations.collection.get'                    |
      | 'inventory-storage.locations.item.post'                         |
      | 'inventory-storage.material-types.collection.get'               |
      | 'inventory-storage.material-types.item.post'                    |
      | 'inventory-storage.nature-of-content-terms.collection.get'      |
      | 'inventory-storage.service-points.collection.get'               |
      | 'inventory-storage.service-points.item.post'                    |
      | 'inventory-storage.statistical-code-types.collection.get'       |
      | 'inventory-storage.statistical-code-types.item.post'            |
      | 'inventory-storage.statistical-codes.collection.get'            |
      | 'inventory-storage.statistical-codes.item.post'                 |
      | 'lists.collection.get'                                          |
      | 'lists.collection.post'                                         |
      | 'lists.item.contents.get'                                       |
      | 'lists.item.delete'                                             |
      | 'lists.item.export.download.get'                                |
      | 'lists.item.export.get'                                         |
      | 'lists.item.export.post'                                        |
      | 'lists.item.get'                                                |
      | 'lists.item.post'                                               |
      | 'lists.item.refresh.cancel'                                     |
      | 'lists.item.update'                                             |
      | 'lists.item.versions.collection.get'                            |
      | 'lists.item.versions.item.get'                                  |
      | 'locale.item.get'                                               |
      | 'proxiesfor.collection.get'                                     |
      | 'orders.acquisition-methods.collection.get'                     |
      | 'orders.item.get'                                               |
      | 'orders.po-lines.item.get'                                      |
      | 'organizations-storage.categories.collection.get'               |
      | 'organizations-storage.organization-types.collection.get'       |
      | 'organizations.organizations.collection.get'                    |
      | 'search.instances.collection.get'                               |
      | 'source-storage.records.collection.get'                         |
      | 'source-storage.records.post'                                   |
      | 'source-storage.snapshots.post'                                 |
      | 'source-storage.source-records.collection.get'                  |
      | 'tags.collection.get'                                           |
      | 'tenant-addresses.collection.get'                               |
      | 'usergroups.collection.get'                                     |
      | 'usergroups.item.post'                                          |
      | 'users.collection.get'                                          |
      | 'users.item.delete'                                             |
      | 'users.item.get'                                                |
      | 'users.item.post'                                               |

  Scenario: create tenant and users for testing
    Given call read('classpath:common/eureka/setup-users.feature')
    * eval java.lang.System.setProperty('testUser1Id', karate.get('userId'))

  Scenario: Add sample data for queries
    Given call read('classpath:athena/mod-lists/features/util/add-list-data.feature')

  Scenario: create second user for testing
    * def testUserName = testUser.name
    * def testUser = {tenant: "#(testTenant)", name: '#(testUser2.name)', password: '#(generatePassword(testUser2.name))'}
    Given call read('classpath:common/eureka/setup-users.feature@getAuthorizationToken')
    Given call read('classpath:common/eureka/setup-users.feature@createTestUser')
    * eval java.lang.System.setProperty('testUser2Id', karate.get('userId'))
    Given call read('classpath:common/eureka/setup-users.feature@specifyUserCredentials')
    Given call read('classpath:common/eureka/setup-users.feature@addUserCapabilities')
    * def testUser = {tenant: "#(testTenant)", name: '#(testUserName)', password: '#(generatePassword(testUserName))'}
