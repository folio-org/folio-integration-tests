Feature: Seed data for the MARC byte-position test cases (FAT-29029; TestRail C1632081, C1632082, C1632083)

  # Seed records are mapped back to their case labels (R1-R7, A1-A6) through the label carried in 245 $a / 100 $a,
  # e.g. "FAT-29029 byte positions R1 Baseline". The .mrc files are built from the record tables in the cases.

  Background:
    * url baseUrl
    * configure retry = { count: 60, interval: 3000 }
    * def h = call read('classpath:athena/mod-fqm-manager/features/util/marc-positions/marc-positions-helpers.js')
    * def marcDataPath = 'classpath:athena/mod-fqm-manager/features/samples/marc-data/'

  # Imports the 7 bib records with "Default - Create instance and SRS MARC Bib".
  # Returns: bibIds { R1: instanceId, ... }, bibRecordIds { R1: SRS record id, ... }, bibLeaders { R1: leader, ... }
  @SeedBibs
  Scenario: Import the bib records
    # The test tenant has no reference data; the default instance mapping falls back to this instance type, so it must exist.
    Given path 'instance-types'
    And request { id: 'fe19bae4-da28-472b-be90-d442e2428ead', name: 'unspecified', code: 'zzz', source: 'rdacontent' }
    When method POST
    Then assert responseStatus == 201 || responseStatus == 422

    * def imported = call read('@ImportMarcFile') { fileName: 'marc_bib_records_ldr_006-008.mrc', recordType: 'MARC_BIB', labelTag: '245', externalIdKey: 'instanceId', expectedRecords: 7, jobProfileInfo: { id: 'e34d7b92-9b83-11eb-a8b3-0242ac130003', name: 'Default - Create instance and SRS MARC Bib', dataType: 'MARC' } }
    * def bibIds = imported.externalIds
    * def bibRecordIds = imported.recordIds
    * def bibLeaders = imported.leaders
    * match karate.keysOf(bibIds) contains only ['R1', 'R2', 'R3', 'R4', 'R5', 'R6', 'R7']

  # Creates F1, an instance without a MARC record. Returns: folioInstanceId
  @SeedFolioInstance
  Scenario: Create the FOLIO instance
    * def folioInstanceId = uuid()
    Given path 'inventory/instances'
    And request { id: '#(folioInstanceId)', title: 'F1 FOLIO instance', source: 'FOLIO', instanceTypeId: 'c8a1b47a-51f3-493b-9f9e-aaeb38ad804f' }
    When method POST
    Then status 201

  # Imports the 6 authority records with a job profile that matches on 010 $a: update on match, create on non-match.
  # Returns: authorityIds { A1: authorityId, ... }
  @SeedAuthorities
  Scenario: Import the authority records
    # The test tenant has no authority source files; a source file whose code matches the seeded identifiers' prefix is created so the import can derive naturalId.
    Given path 'authority-source-files'
    And request { id: '0a7c4e2d-3d1b-4f0e-9a52-29029f00a001', name: 'FAT-29029 local source file', code: 'fat', type: 'Names', baseUrl: 'http://fat29029.example.org/' }
    When method POST
    Then assert responseStatus == 201 || responseStatus == 422

    * def suffix = random_string() + randomMillis()
    * def defaultCreateAuthorityActionId = '7915c72e-c6af-4962-969d-403c7238b051'

    Given path 'data-import-profiles/mappingProfiles'
    And request
      """
      {
        "profile": {
          "name": "#('FAT-29029 authority update mapping ' + suffix)",
          "incomingRecordType": "MARC_AUTHORITY",
          "existingRecordType": "MARC_AUTHORITY",
          "mappingDetails": {
            "name": "marcAuthority",
            "recordType": "MARC_AUTHORITY",
            "mappingFields": [
              { "name": "discoverySuppress", "enabled": "true", "path": "marcAuthority.discoverySuppress", "booleanFieldAction": "IGNORE", "subfields": [] },
              { "name": "hrid", "enabled": "true", "path": "marcAuthority.hrid", "value": "", "subfields": [] }
            ],
            "marcMappingDetails": [],
            "marcMappingOption": "UPDATE"
          }
        },
        "addedRelations": [],
        "deletedRelations": []
      }
      """
    When method POST
    Then status 201
    * def mappingProfileId = response.id

    Given path 'data-import-profiles/actionProfiles'
    And request
      """
      {
        "profile": { "name": "#('FAT-29029 authority update action ' + suffix)", "action": "UPDATE", "folioRecord": "MARC_AUTHORITY" },
        "addedRelations": [
          { "masterProfileId": null, "masterProfileType": "ACTION_PROFILE", "detailProfileId": "#(mappingProfileId)", "detailProfileType": "MAPPING_PROFILE", "order": 0 }
        ],
        "deletedRelations": []
      }
      """
    When method POST
    Then status 201
    * def updateActionProfileId = response.id

    Given path 'data-import-profiles/matchProfiles'
    And request
      """
      {
        "profile": {
          "name": "#('FAT-29029 authority 010 $a match ' + suffix)",
          "incomingRecordType": "MARC_AUTHORITY",
          "existingRecordType": "MARC_AUTHORITY",
          "matchDetails": [
            {
              "matchCriterion": "EXACTLY_MATCHES",
              "incomingRecordType": "MARC_AUTHORITY",
              "incomingMatchExpression": {
                "dataValueType": "VALUE_FROM_RECORD",
                "fields": [
                  { "label": "field", "value": "010" },
                  { "label": "indicator1", "value": " " },
                  { "label": "indicator2", "value": " " },
                  { "label": "recordSubfield", "value": "a" }
                ]
              },
              "existingRecordType": "MARC_AUTHORITY",
              "existingMatchExpression": {
                "dataValueType": "VALUE_FROM_RECORD",
                "fields": [
                  { "label": "field", "value": "010" },
                  { "label": "indicator1", "value": " " },
                  { "label": "indicator2", "value": " " },
                  { "label": "recordSubfield", "value": "a" }
                ]
              }
            }
          ]
        },
        "addedRelations": [],
        "deletedRelations": []
      }
      """
    When method POST
    Then status 201
    * def matchProfileId = response.id

    * def jobProfileName = 'FAT-29029 authority update or create ' + suffix
    Given path 'data-import-profiles/jobProfiles'
    And request
      """
      {
        "profile": { "name": "#(jobProfileName)", "dataType": "MARC" },
        "addedRelations": [
          { "masterProfileId": null, "masterProfileType": "JOB_PROFILE", "detailProfileId": "#(matchProfileId)", "detailProfileType": "MATCH_PROFILE", "order": 0 },
          { "masterProfileId": "#(matchProfileId)", "masterProfileType": "MATCH_PROFILE", "detailProfileId": "#(updateActionProfileId)", "detailProfileType": "ACTION_PROFILE", "reactTo": "MATCH", "order": 0 },
          { "masterProfileId": "#(matchProfileId)", "masterProfileType": "MATCH_PROFILE", "detailProfileId": "#(defaultCreateAuthorityActionId)", "detailProfileType": "ACTION_PROFILE", "reactTo": "NON_MATCH", "order": 0 }
        ],
        "deletedRelations": []
      }
      """
    When method POST
    Then status 201
    * def jobProfileId = response.id

    * def imported = call read('@ImportMarcFile') { fileName: 'marc_authority_records_ldr_008.mrc', recordType: 'MARC_AUTHORITY', labelTag: '100', externalIdKey: 'authorityId', expectedRecords: 6, jobProfileInfo: { id: '#(jobProfileId)', name: '#(jobProfileName)', dataType: 'MARC' } }
    * def authorityIds = imported.externalIds
    * match karate.keysOf(authorityIds) contains only ['A1', 'A2', 'A3', 'A4', 'A5', 'A6']

  # Argument: authorityIds { A1: authorityId, ... }
  @DeleteAuthorities
  Scenario: Delete the imported authorities
    * def idList = karate.valuesOf(authorityIds)
    * def deleteOne = function(id) { karate.call('@DeleteAuthority', { authorityId: id }) }
    * karate.forEach(idList, deleteOne)

  @ignore @DeleteAuthority
  Scenario: Delete one authority
    Given path 'authority-storage/authorities', authorityId
    When method DELETE
    Then status 204

  # Arguments: fileName, recordType, labelTag, externalIdKey, expectedRecords, jobProfileInfo
  # Returns: externalIds, recordIds and leaders, each keyed by seed label
  @ignore @ImportMarcFile
  Scenario: Upload and import a MARC file
    Given path 'data-import/uploadDefinitions'
    And request { fileDefinitions: [{ name: '#(fileName)' }] }
    When method POST
    Then status 201
    * def uploadDefinitionId = response.id
    * def fileDefinitionId = response.fileDefinitions[0].id

    Given path 'data-import/uploadUrl'
    And param filename = fileName
    When method GET
    Then status 200
    * def uploadUrl = response.url
    * def uploadKey = response.key
    * def uploadId = response.uploadId

    Given url uploadUrl
    And header Content-Type = 'application/octet-stream'
    And request karate.readAsBytes(marcDataPath + fileName)
    When method PUT
    Then status 200
    # Header names are case-insensitive; S3-compatible stores differ in how they spell ETag.
    * def eTag = karate.response.header('etag')
    * url baseUrl

    Given path 'data-import/uploadDefinitions', uploadDefinitionId, 'files', fileDefinitionId, 'assembleStorageFile'
    And request { uploadId: '#(uploadId)', key: '#(uploadKey)', tags: ['#(eTag)'] }
    When method POST
    Then status 204

    Given path 'data-import/uploadDefinitions', uploadDefinitionId
    When method GET
    Then status 200
    * def uploadDefinition = response

    Given path 'data-import/uploadDefinitions', uploadDefinitionId, 'processFiles'
    And request { uploadDefinition: '#(uploadDefinition)', jobProfileInfo: '#(jobProfileInfo)' }
    When method POST
    Then status 204

    # The job for this upload is found by its S3 key. With file splitting on, it is a COMPOSITE_PARENT whose records
    # live under its children; otherwise it is a single job holding the records itself.
    * def isTopLevelJobForKey = function(job) { return job.sourcePath == uploadKey && job.subordinationType != 'COMPOSITE_CHILD' }
    * def isDone = function(job) { return job.status == 'COMMITTED' || job.status == 'ERROR' || job.status == 'DISCARDED' || job.status == 'CANCELLED' }
    Given path 'metadata-provider/jobExecutions'
    And params { limit: 1000, sortBy: 'started_date,desc' }
    And retry until responseStatus == 200 && karate.filter(karate.get('response.jobExecutions', []), function(job) { return isTopLevelJobForKey(job) && isDone(job) }).length > 0
    When method GET
    Then status 200
    * def job = karate.filter(response.jobExecutions, isTopLevelJobForKey)[0]
    * match job.status == 'COMMITTED'

    * def snapshotIds = [job.id]
    * if (job.subordinationType == 'COMPOSITE_PARENT') karate.set('snapshotIds', karate.call('@ChildJobIds', { parentJobId: job.id }).childJobIds)

    * def fetchRecords = function(snapshotId) { return karate.call('@SourceRecords', { snapshotId: snapshotId, recordType: recordType, externalIdKey: externalIdKey }).sourceRecords }
    * def collectRecords =
      """
      function() {
        var all = [];
        snapshotIds.forEach(function(id) {
          var records = fetchRecords(id);
          for (var i = 0; i < records.length; i++) all.push(records[i]);
        });
        return all;
      }
      """
    * def sourceRecords = collectRecords()
    * match karate.sizeOf(sourceRecords) == expectedRecords

    * def mapRecords =
      """
      function() {
        var out = { externalIds: {}, recordIds: {}, leaders: {} };
        sourceRecords.forEach(function(r) {
          var label = h.seedLabel(r.parsedRecord.content, labelTag);
          out.externalIds[label] = r.externalIdsHolder[externalIdKey];
          out.recordIds[label] = r.recordId;
          out.leaders[label] = r.parsedRecord.content.leader;
        });
        return out;
      }
      """
    * def mapped = mapRecords()
    * def externalIds = mapped.externalIds
    * def recordIds = mapped.recordIds
    * def leaders = mapped.leaders

  @ignore @ChildJobIds
  Scenario: Child jobs of a split import
    Given path 'change-manager/jobExecutions', parentJobId, 'children'
    And param limit = 1000
    And retry until responseStatus == 200 && response.jobExecutions.length > 0
    When method GET
    Then status 200
    * def childJobIds = karate.jsonPath(response, '$.jobExecutions[*].id')

  # Waits until the snapshot's records exist and are linked to their instance/authority.
  @ignore @SourceRecords
  Scenario: Source records of one import snapshot
    * def linked = function(records) { return karate.filter(records, function(r) { return !!(r.externalIdsHolder && r.externalIdsHolder[externalIdKey]) }).length }
    Given path 'source-storage/source-records'
    And params { snapshotId: '#(snapshotId)', recordType: '#(recordType)', limit: 1000 }
    And retry until responseStatus == 200 && response.totalRecords > 0 && linked(response.sourceRecords) == response.sourceRecords.length
    When method GET
    Then status 200
    * def sourceRecords = response.sourceRecords
