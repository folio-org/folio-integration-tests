@ignore
Feature: Run synchronous query
  # parameters: entityTypeId, fqlQuery, fields
  # returns: content, totalRecords

  Background:
    * url baseUrl

  Scenario: Run synchronous query
    Given path 'query'
    And params { entityTypeId: '#(entityTypeId)', query: '#(fqlQuery)', fields: '#(fields)', limit: 100 }
    When method GET
    Then status 200
    * def content = response.content
    * def totalRecords = response.totalRecords
