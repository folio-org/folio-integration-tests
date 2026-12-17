@ignore
Feature: Create request
  # parameters: requestRecord
  # requestRecord is the request storage record; fields a case leaves out stay empty, like the item of a title-level request

  Background:
    * url baseUrl

  Scenario: Create request
    Given path 'request-storage/requests'
    And request requestRecord
    When method POST
    Then status 201
