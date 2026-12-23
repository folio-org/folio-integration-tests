Feature: Run FQM queries for the MARC byte-position test cases

  # Common request pattern from TestRail C1632081, C1632082 and C1632083: POST /query, then
  # GET /query/{queryId}?includeResults=true until the query finishes.
  #
  # Arguments (passed by the caller):
  #   entityTypeId  - entity type to query
  #   query         - FQL query as a JSON object
  #   fields        - extra result fields (the ID field is always included; queried MARC fields are added by FQM)
  #   idField       - ID field used by the narrowing rule and to identify rows (e.g. 'instance.id')
  #   ids           - IDs of the seeded records; the query is wrapped as {"$and": [<query>, {idField: {"$in": ids}}]}
  #   narrowQuery   - optional, default true; false submits the query exactly as given (rejection steps)

  Background:
    * url baseUrl
    * configure retry = { count: 60, interval: 1000 }
    * def h = call read('classpath:athena/mod-fqm-manager/features/util/marc-positions/marc-positions-helpers.js')
    * def shouldNarrow = karate.get('narrowQuery', true)
    * def fqlQuery = shouldNarrow ? h.narrow(query, idField, ids) : JSON.stringify(query)
    * def queryFields = karate.append([idField], karate.get('fields', []))

  # Returns: status (SUCCESS, FAILED, ... or REJECTED_ON_SUBMIT), content, totalRecords, failureReason, submitStatus
  @Query
  Scenario: Submit a query and wait for its results
    Given path 'query'
    And request { entityTypeId: '#(entityTypeId)', fqlQuery: '#(fqlQuery)', fields: '#(queryFields)' }
    When method POST
    * def submitStatus = responseStatus
    * def submitResponse = response
    * def status = 'REJECTED_ON_SUBMIT'
    * def content = []
    * if (submitStatus != 201) karate.abort()

    * def queryId = response.queryId
    Given path 'query', queryId
    And params { includeResults: true, limit: 100, offset: 0 }
    And retry until response.status != 'QUEUED' && response.status != 'IN_PROGRESS'
    When method GET
    Then status 200
    * def status = response.status
    * def content = karate.get('response.content', [])
    * def totalRecords = response.totalRecords
    * def failureReason = karate.get('response.failureReason', null)

  # Returns: rejected (true when the submit or the results request returned 400, or the query ended FAILED with a failureReason), detail
  @ExpectRejected
  Scenario: Submit a query that must be rejected
    Given path 'query'
    And request { entityTypeId: '#(entityTypeId)', fqlQuery: '#(fqlQuery)', fields: '#(queryFields)' }
    When method POST
    * def submitStatus = responseStatus
    * def rejected = submitStatus == 400
    * def detail = { fqlQuery: '#(fqlQuery)', submitStatus: '#(submitStatus)', response: '#(response)' }
    * if (submitStatus != 201) karate.abort()

    * def queryId = response.queryId
    Given path 'query', queryId
    And retry until response.status != 'QUEUED' && response.status != 'IN_PROGRESS'
    When method GET
    * def getStatus = responseStatus
    * def rejected = getStatus == 400 || (response.status == 'FAILED' && !!response.failureReason)
    * def detail = { fqlQuery: '#(fqlQuery)', submitStatus: '#(submitStatus)', getStatus: '#(getStatus)', response: '#(response)' }
