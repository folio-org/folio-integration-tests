@ignore
Feature: Create request reference data
  # parameters: suffix
  # returns: instanceTypeId, holdingsSourceId, loanTypeId, materialTypeId, materialTypeName, holdingsLocationId, holdingsLocationName, itemLocationId, itemLocationName, pickupServicePointId, pickupServicePointName, retrievalServicePointId, retrievalServicePointName, patronGroupId, patronGroupName, cancellationReasonId, cancellationReasonName

  Background:
    * url baseUrl

  Scenario: Create request reference data
    * def instanceTypeId = call uuid
    Given path 'instance-types'
    And request { id: '#(instanceTypeId)', name: '#("Request case type " + suffix)', code: '#("rq" + suffix)', source: 'local' }
    When method POST
    Then status 201

    * def holdingsSourceId = call uuid
    Given path 'holdings-sources'
    And request { id: '#(holdingsSourceId)', name: '#("Request case source " + suffix)', source: 'local' }
    When method POST
    Then status 201

    * def loanTypeId = call uuid
    Given path 'loan-types'
    And request { id: '#(loanTypeId)', name: '#("Request case loan type " + suffix)' }
    When method POST
    Then status 201

    * def materialTypeId = call uuid
    * def materialTypeName = 'Request case material ' + suffix
    Given path 'material-types'
    And request { id: '#(materialTypeId)', name: '#(materialTypeName)', source: 'local' }
    When method POST
    Then status 201

    * def pickupServicePointId = call uuid
    * def pickupServicePointName = 'Request pickup desk ' + suffix
    Given path 'service-points'
    And request { id: '#(pickupServicePointId)', name: '#(pickupServicePointName)', code: '#("RQPICK" + suffix)', discoveryDisplayName: '#(pickupServicePointName)', pickupLocation: true, holdShelfExpiryPeriod: { duration: 7, intervalId: 'Days' } }
    When method POST
    Then status 201

    * def retrievalServicePointId = call uuid
    * def retrievalServicePointName = 'Request retrieval desk ' + suffix
    Given path 'service-points'
    And request { id: '#(retrievalServicePointId)', name: '#(retrievalServicePointName)', code: '#("RQRET" + suffix)', discoveryDisplayName: '#(retrievalServicePointName)' }
    When method POST
    Then status 201

    * def institutionId = call uuid
    Given path 'location-units/institutions'
    And request { id: '#(institutionId)', name: '#("Request institution " + suffix)', code: '#("RQI" + suffix)' }
    When method POST
    Then status 201

    * def campusId = call uuid
    Given path 'location-units/campuses'
    And request { id: '#(campusId)', institutionId: '#(institutionId)', name: '#("Request campus " + suffix)', code: '#("RQC" + suffix)' }
    When method POST
    Then status 201

    * def libraryId = call uuid
    Given path 'location-units/libraries'
    And request { id: '#(libraryId)', campusId: '#(campusId)', name: '#("Request library " + suffix)', code: '#("RQL" + suffix)' }
    When method POST
    Then status 201

    # Holdings and items get different locations, so a case can tell the holdings location from the item location
    * def holdingsLocationId = call uuid
    * def holdingsLocationName = 'Request stacks ' + suffix
    Given path 'locations'
    And request { id: '#(holdingsLocationId)', name: '#(holdingsLocationName)', code: '#("RQSTACKS" + suffix)', institutionId: '#(institutionId)', campusId: '#(campusId)', libraryId: '#(libraryId)', primaryServicePoint: '#(retrievalServicePointId)', servicePointIds: ['#(retrievalServicePointId)'] }
    When method POST
    Then status 201

    * def itemLocationId = call uuid
    * def itemLocationName = 'Request reserve shelf ' + suffix
    Given path 'locations'
    And request { id: '#(itemLocationId)', name: '#(itemLocationName)', code: '#("RQRESERVE" + suffix)', institutionId: '#(institutionId)', campusId: '#(campusId)', libraryId: '#(libraryId)', primaryServicePoint: '#(retrievalServicePointId)', servicePointIds: ['#(retrievalServicePointId)'] }
    When method POST
    Then status 201

    * def patronGroupId = call uuid
    * def patronGroupName = 'Request patrons ' + suffix
    Given path 'groups'
    And request { id: '#(patronGroupId)', group: '#(patronGroupName)', desc: 'Patron group of the request cases' }
    When method POST
    Then status 201

    * def cancellationReasonId = call uuid
    * def cancellationReasonName = 'Patron no longer needs the item ' + suffix
    Given path 'cancellation-reason-storage/cancellation-reasons'
    And request { id: '#(cancellationReasonId)', name: '#(cancellationReasonName)', description: 'Cancelled at the request of the patron' }
    When method POST
    Then status 201
