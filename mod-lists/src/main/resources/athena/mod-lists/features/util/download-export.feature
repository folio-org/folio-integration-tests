Feature: Download a list export as text

  # Arguments: listId, exportId. Returns: csvText (the export decoded as UTF-8)
  Background:
    * url baseUrl

  Scenario: Download a list export
    Given path 'lists', listId, 'exports', exportId, 'download'
    When method GET
    Then status 200
    * def csvText = new java.lang.String(responseBytes, 'UTF-8') + ''
