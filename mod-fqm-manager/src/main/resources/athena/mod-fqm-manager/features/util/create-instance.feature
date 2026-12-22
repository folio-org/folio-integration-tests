@ignore
Feature: Create instance
  # parameters: instanceId, title, instanceTypeId

  Background:
    * url baseUrl

  Scenario: Create instance
    Given path 'instance-storage/instances'
    And request { id: '#(instanceId)', title: '#(title)', source: 'Local', instanceTypeId: '#(instanceTypeId)' }
    When method POST
    Then status 201
