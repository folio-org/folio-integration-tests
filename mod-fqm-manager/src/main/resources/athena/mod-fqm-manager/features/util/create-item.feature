@ignore
Feature: Create item
  # parameters: itemId, holdingsId, barcode, status, callNumber, materialTypeId, loanTypeId, locationId

  Background:
    * url baseUrl

  Scenario: Create item
    Given path 'item-storage/items'
    And request { id: '#(itemId)', holdingsRecordId: '#(holdingsId)', barcode: '#(barcode)', status: { name: '#(status)' }, itemLevelCallNumber: '#(callNumber)', materialTypeId: '#(materialTypeId)', permanentLoanTypeId: '#(loanTypeId)', permanentLocationId: '#(locationId)' }
    When method POST
    Then status 201
