Feature: mod-data-export-spring integration tests

  Background:
    * print karate.info.scenarioName
    * url baseUrl

    * def random = callonce randomMillis
    * def testTenant = 'testexport' + random
    * def testTenantId = callonce uuid
    * def testAdmin = { tenant: '#(testTenant)', name: 'test-admin', password: '#(generatePassword("test-admin"))' }
    * def testUser = { tenant: '#(testTenant)', name: 'test-user', password: '#(generatePassword("test-user"))' }

    # Create tenant and users, initialize data
    * callonce read('classpath:thunderjet/mod-data-export-spring/init-data-export-spring.feature')

    # Wipe data afterwards
    * configure afterFeature = function() { karate.call('classpath:common/eureka/destroy-data.feature'); }


  Scenario: Edifact Orders Export
    * call read('features/edifact-orders-export.feature')

  Scenario: Claims Export
    * call read('features/claims-export.feature')

  Scenario: Claims Export routed by acquisition method
    * call read('features/claims-export-acquisition-method.feature')

  Scenario: Orders and Claims Export sent by email
    * call read('features/email-export.feature')

  Scenario: Already exported order is not included repeatedly in next exports AND title special characters are escaped in EDI
    * call read('features/exported-order-not-repeated-in-next-exports.feature')

  Scenario: Automatic export flag triggers EDIFACT orders export
    * call read('features/automatic-export-flag-triggers-edifact-export.feature')

  Scenario: Order With Manual Disabled And POL Automatic Export Enabled Triggers EDIFACT Export
    * call read('features/edifact-export-manual-disabled-pol-automatic-export-enabled.feature')
