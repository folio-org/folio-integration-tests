Feature: Update a local MARC Bib with a failed share via Data Import with 999 ff $i match in a Consortia environment

  # MODINV-1443: a failed share leaves the SRS record of the local MARC instance ACTUAL in the Member tenant
  # and a DELETED copy of it in the Central tenant. MARC-to-MARC matching must not match the DELETED copy:
  # an import started in the Central tenant takes no action, and an import started in the Member tenant
  # updates the local record. Sharing is made to fail with a statistical code that exists in the Member tenant only.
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

  @C1621479
  Scenario: Local MARC Bib with failed share is updated via Data import with 999 ff $i match from Member tenant only
    * def originalTitle = 'MODINV1443 failed share ' + runId
    * def centralTitle = originalTitle + ' Updated in Central'
    * def memberTitle = originalTitle + ' Updated in Member'
    * def profileName = 'C1621479 Update MARC Bib by 999 ff $i ' + runId

    # Preconditions: Data import profiles exist in the Central and in the Member tenant
    * def testTenant = centralTenant
    * def testUser = consortiaAdmin
    * def centralProfile = call read(setupProfileFeature) { profileName: '#(profileName)' }

    * def testTenant = universityTenant
    * def testUser = universityUser1
    * def memberProfile = call read(setupProfileFeature) { profileName: '#(profileName)' }

    # Preconditions: statistical code exists in the Member tenant only
    * def statisticalCodeTypeId = uuid()
    Given path 'statistical-code-types'
    And headers headersMember
    And request { id: '#(statisticalCodeTypeId)', name: '#("C1621479 local code type " + runId)', source: 'local' }
    When method POST
    Then status 201

    * def statisticalCodeId = uuid()
    Given path 'statistical-codes'
    And headers headersMember
    And request { id: '#(statisticalCodeId)', code: '#("C1621479-" + runId)', name: '#("MODINV1443 local code " + runId)', statisticalCodeTypeId: '#(statisticalCodeTypeId)', source: 'local' }
    When method POST
    Then status 201

    # Preconditions: local MARC instance with an SRS MARC Bib record and the statistical code in the Member tenant
    * def marcBibJson = read('classpath:promin/data-import/samples/marcBib.mrc.json')
    * def field245 = marcBibJson.fields.find(field => field['245'])
    * field245['245'] = { ind1: '1', ind2: '0', subfields: [ { a: originalTitle } ] }
    * def created = call read(importMarcJsonFeature) { marcJsonObject: '#(marcBibJson)', fileName: '#("C1621479-create-" + runId)', jobName: 'createInstance', actionStatus: 'CREATED' }
    * def instanceId = created.instanceId

    * configure headers = null
    * call login universityUser1
    * headersMember['x-okapi-token'] = okapitoken

    Given path 'inventory/instances', instanceId
    And headers headersMember
    When method GET
    Then status 200
    * def instanceToUpdate = response
    * set instanceToUpdate.statisticalCodeIds = ['#(statisticalCodeId)']

    Given path 'inventory/instances', instanceId
    And headers headersMember
    And request instanceToUpdate
    When method PUT
    Then status 204

    # Step 1: the instance is a local MARC instance with the statistical code
    Given path 'inventory/instances', instanceId
    And headers headersMember
    When method GET
    Then status 200
    And match response.source == 'MARC'
    And match response.title == originalTitle
    And match response.statisticalCodeIds == ['#(statisticalCodeId)']

    # Step 2: sharing fails, because the Central tenant does not know the statistical code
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
    And match response.sharingInstances[0].status == 'ERROR'
    And match response.sharingInstances[0].error contains statisticalCodeId

    # Step 3: the instance is still local and keeps the statistical code
    Given path 'inventory/instances', instanceId
    And headers headersMember
    When method GET
    Then status 200
    And match response.source == 'MARC'
    And match response.statisticalCodeIds == ['#(statisticalCodeId)']

    Given path 'search/instances'
    And headers headersMember
    And param query = 'title all "' + runId + '"'
    And param expandAll = true
    And retry until response.totalRecords == 1
    When method GET
    Then status 200
    And match response.instances[0].id == instanceId
    And match response.instances[0].shared == false

    # Steps 4-5: the instance does not exist in the Central tenant
    Given path 'inventory/instances', instanceId
    And headers headersCentral
    When method GET
    Then status 404

    Given path 'search/instances'
    And headers headersCentral
    And param query = 'title all "' + runId + '"'
    When method GET
    Then status 200
    And match response.totalRecords == 0

    # The record of the Member tenant is ACTUAL, the Central tenant keeps the DELETED copy of it
    Given path 'source-storage/records', instanceId, 'formatted'
    And param idType = 'INSTANCE'
    And headers headersMember
    When method GET
    Then status 200
    And match response.state == 'ACTUAL'
    * def srsId = response.matchedId

    Given path 'source-storage/records', instanceId, 'formatted'
    And param idType = 'INSTANCE'
    And headers headersCentral
    And retry until responseStatus == 200 && response.state == 'DELETED'
    When method GET
    Then status 200
    And match response.matchedId == srsId

    # Steps 6-8: export the local instance (MARC) from the Member tenant
    * def headersUser = headersMember
    * def exported = call read(exportRecordFeature) { instanceId: '#(instanceId)', dataExportJobProfileId: '#(defaultJobProfileId)', fileName: '#("C1621479-export-" + runId + ".mrc")' }

    # Step 9: prepare both update files, the 999 ff field stays untouched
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

    * def centralFileName = 'C1621479-update-central-' + runId
    * def memberFileName = 'C1621479-update-member-' + runId
    * javaWriteData.writeByteArrayToFile(centralRecord, 'target/' + centralFileName + '.mrc')
    * javaWriteData.writeByteArrayToFile(memberRecord, 'target/' + memberFileName + '.mrc')

    # Steps 10-11: import "update-central.mrc" in the Central tenant
    * call login consortiaAdmin
    * headersCentral['x-okapi-token'] = okapitoken
    * configure headers = null
    * def testTenant = centralTenant
    * def testUser = consortiaAdmin
    * def headersUser = headersCentral
    * def jobProfileId = centralProfile.updateJobProfileId
    # A "too many retry attempts" failure inside import-record.feature here means that the Central job
    # ended without job log entries, so check the status of the job execution
    * def centralImport = call read(utilFeature + '@ImportRecord') { fileName: '#(centralFileName)', jobName: 'customJob', filePathFromSourceRoot: '#("file:target/" + centralFileName + ".mrc")' }
    And match centralImport.jobExecution.status == 'COMMITTED'

    # Step 12: nothing is matched in the Central tenant, so no action is taken and no error is reported
    Given path 'metadata-provider/jobLogEntries', centralImport.jobExecution.id
    And headers headersCentral
    And retry until karate.get('response.entries[0].relatedInstanceInfo.actionStatus') != null
    When method GET
    Then status 200
    And match response.entries == '#[1]'
    And match response.entries[0].error == ''
    And match response.entries[0].sourceRecordActionStatus == 'DISCARDED'
    And match response.entries[0].relatedInstanceInfo.actionStatus == 'DISCARDED'

    # Steps 13-14: import "update-member.mrc" in the Member tenant
    * call login universityUser1
    * headersMember['x-okapi-token'] = okapitoken
    * configure headers = null
    * def testTenant = universityTenant
    * def testUser = universityUser1
    * def headersUser = headersMember
    * def jobProfileId = memberProfile.updateJobProfileId
    * def memberImport = call read(utilFeature + '@ImportRecord') { fileName: '#(memberFileName)', jobName: 'customJob', filePathFromSourceRoot: '#("file:target/" + memberFileName + ".mrc")' }
    And match memberImport.jobExecution.status == 'COMMITTED'
    And match memberImport.jobExecution.uiStatus == 'RUNNING_COMPLETE'

    # Step 15: the ACTUAL member record and the DELETED central record are not treated as two matches
    Given path 'metadata-provider/jobLogEntries', memberImport.jobExecution.id
    And headers headersMember
    And retry until karate.get('response.entries[0].relatedInstanceInfo.actionStatus') != null
    When method GET
    Then status 200
    And match response.entries == '#[1]'
    And match response.entries[0].error == ''
    And match response.entries[0].sourceRecordActionStatus == 'UPDATED'
    And match response.entries[0].relatedInstanceInfo.actionStatus == 'UPDATED'

    Given path 'metadata-provider/jobSummary', memberImport.jobExecution.id
    And headers headersMember
    And retry until karate.get('response.sourceRecordSummary.totalUpdatedEntities') == 1 && karate.get('response.instanceSummary.totalUpdatedEntities') == 1
    When method GET
    Then status 200
    And match response.totalErrors == 0
    And match response.sourceRecordSummary.totalDiscardedEntities == 0
    And match response.instanceSummary.totalDiscardedEntities == 0

    # Step 16: exactly one instance with the updated title, still local and with the statistical code
    Given path 'search/instances'
    And headers headersMember
    And param query = 'title all "' + runId + '"'
    And param expandAll = true
    And retry until response.totalRecords == 1 && response.instances[0].title == memberTitle
    When method GET
    Then status 200
    And match response.instances[0].id == instanceId
    And match response.instances[0].shared == false

    Given path 'inventory/instances', instanceId
    And headers headersMember
    When method GET
    Then status 200
    And match response.source == 'MARC'
    And match response.title == memberTitle
    And match response.statisticalCodeIds == ['#(statisticalCodeId)']

    # The instance has not appeared in the Central tenant, including by late search indexing
    * call login consortiaAdmin
    * headersCentral['x-okapi-token'] = okapitoken
    * configure headers = null

    Given path 'search/instances'
    And headers headersCentral
    And param query = 'title all "' + runId + '"'
    When method GET
    Then status 200
    And match response.totalRecords == 0
