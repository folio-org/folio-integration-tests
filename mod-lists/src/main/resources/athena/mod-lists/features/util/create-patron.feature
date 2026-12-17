@ignore
Feature: Create patron
  # parameters: userId, barcode, firstName, lastName, patronGroupId

  Background:
    * url baseUrl

  Scenario: Create patron
    Given path 'users'
    And request { id: '#(userId)', username: '#("patron-" + barcode.toLowerCase())', barcode: '#(barcode)', active: true, type: 'patron', patronGroup: '#(patronGroupId)', personal: { firstName: '#(firstName)', lastName: '#(lastName)' } }
    When method POST
    Then status 201
