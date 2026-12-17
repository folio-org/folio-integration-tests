@ignore
Feature: Create holdings
  # parameters: holdingsId, instanceId, locationId, sourceId

  Background:
    * url baseUrl

  Scenario: Create holdings
    Given path 'holdings-storage/holdings'
    And request { id: '#(holdingsId)', instanceId: '#(instanceId)', permanentLocationId: '#(locationId)', sourceId: '#(sourceId)' }
    When method POST
    Then status 201
