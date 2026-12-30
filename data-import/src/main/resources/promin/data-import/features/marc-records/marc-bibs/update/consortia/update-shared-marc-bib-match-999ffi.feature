Feature: Update a shared MARC Bib via Data Import with 999 ff $i match in a Consortia environment

  # MODINV-1443: after a local MARC instance is shared, its SRS record exists in both the Member tenant
  # (DELETED) and the Central tenant (ACTUAL). MARC-to-MARC matching must treat them as one record,
  # both for an import started in the Central tenant and for an import started in the Member tenant.
  # The University tenant plays the role of "Member 1". universityUser1 acts in the Member tenant and
  # consortiaAdmin acts in the Central tenant.

  Background:
    * url baseUrl
    * call read('classpath:promin/data-import/global/common-functions.feature')

    * def login = read('classpath:common-consortia/eureka/initData.feature@Login')
    * def setupProfileFeature = 'classpath:promin/data-import/global/setup-marc-to-marc-update-profile.feature'
    * def importMarcJsonFeature = 'classpath:promin/data-import/global/import-marc-json-and-verify.feature'

    * call login consortiaAdmin
    * def headersCentral = { 'Content-Type': 'application/json', 'x-okapi-token': '#(okapitoken)', 'x-okapi-tenant': '#(centralTenant)', 'Accept': '*/*' }

    * call login universityUser1
    * def headersMember = { 'Content-Type': 'application/json', 'x-okapi-token': '#(okapitoken)', 'x-okapi-tenant': '#(universityTenant)', 'Accept': '*/*', 'Authtoken-Refresh-Cache': 'true' }

    # Clear 'configure headers' made by initData.feature's Background, so util features set their own headers
    * configure headers = null
    * configure retry = { count: 40, interval: 5000 }
    * def runId = epoch + randomString(5)

  @C1621478
  Scenario: Local MARC Bib shared to Central tenant is updated via Data import from Central and then from Member tenant
    * def originalTitle = 'MODINV1443 shared normally ' + runId
    * def centralTitle = originalTitle + ' Updated in Central'
    * def memberTitle = originalTitle + ' Updated in Member'
    * def profileName = 'C1621478 Update MARC Bib by 999 ff $i ' + runId

    # Preconditions: Data import profiles exist in the Central and in the Member tenant
    * def testTenant = centralTenant
    * def testUser = consortiaAdmin
    * def centralProfile = call read(setupProfileFeature) { profileName: '#(profileName)' }

    * def testTenant = universityTenant
    * def testUser = universityUser1
    * def memberProfile = call read(setupProfileFeature) { profileName: '#(profileName)' }

    # Preconditions: local MARC instance with an SRS MARC Bib record in the Member tenant
    * def marcBibJson = read('classpath:promin/data-import/samples/marcBib.mrc.json')
    * def field245 = marcBibJson.fields.find(field => field['245'])
    * field245['245'] = { ind1: '1', ind2: '0', subfields: [ { a: originalTitle } ] }
    * def created = call read(importMarcJsonFeature) { marcJsonObject: '#(marcBibJson)', fileName: '#("C1621478-create-" + runId)', jobName: 'createInstance', actionStatus: 'CREATED' }
    * def instanceId = created.instanceId

    * configure headers = null
    * call login universityUser1
    * headersMember['x-okapi-token'] = okapitoken

    # Step 1: the instance is a local MARC instance
    Given path 'inventory/instances', instanceId
    And headers headersMember
    When method GET
    Then status 200
    And match response.source == 'MARC'
    And match response.title == originalTitle

    # Step 2: share the local instance
    Given path 'consortia', consortiumId, 'sharing/instances'
    And headers headersMember
    And request { id: '#(uuid())', instanceIdentifier: '#(instanceId)', sourceTenantId: '#(universityTenant)', targetTenantId: '#(centralTenant)' }
    When method POST
    Then status 201

    Given path 'consortia', consortiumId, 'sharing/instances'
    And headers headersMember
    And param instanceIdentifier = instanceId
    And param sourceTenantId = universityTenant
    And retry until karate.get('response.sharingInstances[0].status') == 'COMPLETE' || karate.get('response.sharingInstances[0].status') == 'ERROR'
    When method GET
    Then status 200
    And match response.sharingInstances[0].status == 'COMPLETE'

    Given path 'inventory/instances', instanceId
    And headers headersMember
    And retry until response.source == 'CONSORTIUM-MARC'
    When method GET
    Then status 200

    Given path 'source-storage/records', instanceId, 'formatted'
    And param idType = 'INSTANCE'
    And headers headersCentral
    And retry until responseStatus == 200
    When method GET
    Then status 200
    And match response.state == 'ACTUAL'
    * def srsId = response.matchedId

    # The Member tenant keeps the DELETED copy of the same record
    Given path 'source-storage/records', instanceId, 'formatted'
    And param idType = 'INSTANCE'
    And headers headersMember
    When method GET
    Then status 200
    And match response.state == 'DELETED'
    And match response.matchedId == srsId

    # Steps 3-4: export the shared instance (MARC) from the Member tenant
    * def headersUser = headersMember
    * def exported = call read(exportRecordFeature) { instanceId: '#(instanceId)', dataExportJobProfileId: '#(defaultJobProfileId)', fileName: '#("C1621478-export-" + runId + ".mrc")' }

    # Step 5: prepare both update files, the 999 ff field stays untouched
    * def centralRecord = javaWriteData.modifyMarcRecord(exported.exportedBinaryMarcRecord, '245', '1', '0', 'a', centralTitle)
    * def memberRecord = javaWriteData.modifyMarcRecord(exported.exportedBinaryMarcRecord, '245', '1', '0', 'a', memberTitle)
    * def asText = function(bytes) { var JavaString = Java.type('java.lang.String'); return '' + new JavaString(bytes, 'UTF-8') }
    * def subfield999i = '\u001fi' + instanceId
    * def subfield999s = '\u001fs' + srsId
    * def centralRecordText = asText(centralRecord)
    * def memberRecordText = asText(memberRecord)
    And match centralRecordText contains subfield999i
    And match centralRecordText contains subfield999s
    And match memberRecordText contains subfield999i
    And match memberRecordText contains subfield999s

    * def centralFileName = 'C1621478-update-central-' + runId
    * def memberFileName = 'C1621478-update-member-' + runId
    * javaWriteData.writeByteArrayToFile(centralRecord, 'target/' + centralFileName + '.mrc')
    * javaWriteData.writeByteArrayToFile(memberRecord, 'target/' + memberFileName + '.mrc')

    # Steps 6-7: import "update-central.mrc" in the Central tenant
    * call login consortiaAdmin
    * headersCentral['x-okapi-token'] = okapitoken
    * configure headers = null
    * def testTenant = centralTenant
    * def testUser = consortiaAdmin
    * def headersUser = headersCentral
    * def jobProfileId = centralProfile.updateJobProfileId
    * def centralImport = call read(utilFeature + '@ImportRecord') { fileName: '#(centralFileName)', jobName: 'customJob', filePathFromSourceRoot: '#("file:target/" + centralFileName + ".mrc")' }

    # Step 8: the job is completed and the shared instance is matched as one record
    * def centralJob = call read('@VerifyUpdateJob') { jobExecution: '#(centralImport.jobExecution)', jobHeaders: '#(headersCentral)' }

    # Step 9: exactly one instance with the updated title in the Central tenant
    Given path 'search/instances'
    And headers headersCentral
    And param query = 'title all "' + runId + '"'
    And retry until response.totalRecords == 1 && response.instances[0].title == centralTitle
    When method GET
    Then status 200
    And match response.instances[0].id == instanceId

    # Steps 10-11: import "update-member.mrc" in the Member tenant
    * call login universityUser1
    * headersMember['x-okapi-token'] = okapitoken
    * configure headers = null
    * def testTenant = universityTenant
    * def testUser = universityUser1
    * def headersUser = headersMember
    * def jobProfileId = memberProfile.updateJobProfileId
    * def memberImport = call read(utilFeature + '@ImportRecord') { fileName: '#(memberFileName)', jobName: 'customJob', filePathFromSourceRoot: '#("file:target/" + memberFileName + ".mrc")' }

    # Step 12: the DELETED member record and the ACTUAL central record are not treated as two matches
    * def memberJob = call read('@VerifyUpdateJob') { jobExecution: '#(memberImport.jobExecution)', jobHeaders: '#(headersMember)' }

    # Step 13: exactly one instance with the updated title in the Member tenant
    Given path 'search/instances'
    And headers headersMember
    And param query = 'title all "' + runId + '"'
    And retry until response.totalRecords == 1 && response.instances[0].title == memberTitle
    When method GET
    Then status 200
    And match response.instances[0].id == instanceId

  # Verifies that the import job is completed, updated one SRS MARC Bib and one Instance and reported no errors.
  # Expects 'jobExecution' of the finished import and 'jobHeaders' of the tenant the import was started in.
  @Ignore
  @VerifyUpdateJob
  Scenario: Verify MARC Bib update job
    Given path 'metadata-provider/jobLogEntries', jobExecution.id
    And headers jobHeaders
    And retry until karate.get('response.entries[0].relatedInstanceInfo.actionStatus') != null
    When method GET
    Then status 200
    And match response.entries == '#[1]'
    And match response.entries[0].error == ''
    And match response.entries[0].sourceRecordActionStatus == 'UPDATED'
    And match response.entries[0].relatedInstanceInfo.actionStatus == 'UPDATED'
    And match jobExecution.status == 'COMMITTED'
    And match jobExecution.uiStatus == 'RUNNING_COMPLETE'

    Given path 'metadata-provider/jobSummary', jobExecution.id
    And headers jobHeaders
    And retry until karate.get('response.sourceRecordSummary.totalUpdatedEntities') == 1 && karate.get('response.instanceSummary.totalUpdatedEntities') == 1
    When method GET
    Then status 200
    And match response.totalErrors == 0
    And match response.sourceRecordSummary.totalDiscardedEntities == 0
    And match response.instanceSummary.totalDiscardedEntities == 0
