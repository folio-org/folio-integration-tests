@parallel=false
# Orders and claims export with transmission method "Email".
# The worker renders the integration's email template with mod-template-engine and posts the email to mod-email
# (notificationId = export job id). mod-email stores every email it gets, also when there is no SMTP server
# or sending fails (status FAILURE), and answers 200 in both cases. So the stored email shows what was sent
# and runs on any environment. When `mailpitUrl` is configured (local karate-config-<env>.js), the tenant's SMTP
# setting points to Mailpit and the positive scenarios also check the delivered message in Mailpit.
# The scenarios share the tenant's SMTP setting: the unreachable-SMTP scenario changes it and must stay last.
Feature: Orders and claims export sent by email

  Background:
    * print karate.info.scenarioName
    * url baseUrl

    * callonce login testUser
    * def okapitokenUser = okapitoken
    * def headersUser = { 'Content-Type': 'application/json', 'x-okapi-token': '#(okapitokenUser)', 'Accept': 'application/json, text/plain', 'x-okapi-tenant': '#(testTenant)' }
    * configure headers = headersUser

    * def utils = 'classpath:thunderjet/mod-data-export-spring/features/util/export-email/exportEmailUtils.feature'
    * def createEmailTemplate = read(utils + '@CreateEmailTemplate')
    * def createOrderingEmailConfig = read(utils + '@CreateOrderingEmailConfig')
    * def createOpenOrderLine = read(utils + '@CreateOpenOrderLine')
    * def executeConfig = read(utils + '@ExecuteConfig')
    * def findJobOfConfig = read(utils + '@FindJobOfConfig')
    * def waitForJob = read(utils + '@WaitForJob')
    * def getEmailByJobId = read(utils + '@GetEmailByJobId')
    * def countEmailsByJobId = read(utils + '@CountEmailsByJobId')
    * def setSmtp = read(utils + '@SetSmtp')
    * def createLatePiece = read('classpath:thunderjet/mod-data-export-spring/features/util/export-claims/exportClaimUtils.feature@CreateLatePieceForVendor')

    * def decodeBase64 = function(data) { return new java.lang.String(java.util.Base64.getDecoder().decode(data), 'UTF-8') + '' }
    # From karate-config-<env>.js, or from system properties (set by MailpitContainer, -Dmailpit.container=true)
    * def mailpitUrl = karate.get('mailpitUrl', karate.properties['mailpitUrl'] || null)
    * def smtpHost = karate.get('smtpHost', karate.properties['smtpHost'] || 'mailpit')
    * def smtpPort = karate.get('smtpPort', karate.properties['smtpPort'] ? parseInt(karate.properties['smtpPort']) : 1025)
    * def useMailpit = mailpitUrl != null
    # Stored email status: DELIVERED through Mailpit; without an SMTP setting mod-email stores FAILURE
    * def expectedStatus = useMailpit ? 'DELIVERED' : 'FAILURE'
    * def setMailpitSmtp = function() { if (useMailpit) karate.call(utils + '@SetSmtp', { host: smtpHost, port: smtpPort }); return useMailpit }
    * def v = callonce setMailpitSmtp
    # Checks the message in Mailpit, only when mailpitUrl is configured
    * def verifyMailpit = function(check) { if (useMailpit) karate.call(utils + '@VerifyMailpitMessage', check) }

    # Unique per run, so PO numbers don't clash and Mailpit finds only this run's emails
    * def runId = callonce randomMillis
    * def currentDate = callonce getCurrentDate

    * def emailFrom = 'library@example.com'
    * def emailTo = 'vendor@example.com'
    * def emailBcc = ['bcc1@example.com', 'bcc2@example.com']

    # One template for the orders export and one for the claims export (Mustache; the worker always requests text/html)
    * def templateHeader = 'Order{{#orders}} {{order.poNumber}}{{/orders}}'
    * def orderingBody = 'Vendor: {{organization.name}}|{{#orders}}{{#orderLines}}{{orderLine.poLineNumber}}:{{orderLine.titleOrPackage}};{{/orderLines}}{{/orders}}'
    * def claimingBody = 'Vendor: {{organization.name}}|{{#orders}}{{#orderLines}}{{orderLine.poLineNumber}}:{{#orderLine.pieces}}[{{title}}|{{enumeration}}|{{chronology}}|{{displaySummary}}|{{receiptDate}}|{{externalNote}}]{{/orderLine.pieces}};{{/orderLines}}{{/orders}}'
    # One callonce for both ids: callonce caches by step text, so two 'callonce uuid' lines would get the same id
    * def newTemplateIds = function() { return { ordering: java.util.UUID.randomUUID() + '', claiming: java.util.UUID.randomUUID() + '' } }
    * def templateIds = callonce newTemplateIds
    * def orderingTemplateId = templateIds.ordering
    * def claimingTemplateId = templateIds.claiming
    * def v = callonce createEmailTemplate { templateId: '#(orderingTemplateId)', templateHeader: '#(templateHeader)', templateBody: '#(orderingBody)' }
    * def v = callonce createEmailTemplate { templateId: '#(claimingTemplateId)', templateHeader: '#(templateHeader)', templateBody: '#(claimingBody)' }

    * def ediEmailOf = function(templateId) { return { emailFrom: emailFrom, emailTo: emailTo, emailBcc: emailBcc, emailTemplate: templateId } }
    * def piecePattern = function(note) { return '[Claiming Test package|enumeration|chronology|display|' + currentDate + '|' + note + ']' }


  @Positive
  Scenario: Orders export as EDI sent by email
    # 1. Vendor, Ordering email config, open order
    * def orgId = call uuid
    * def orgName = 'EMAILORG1' + runId
    * def configId = call uuid
    * def poNumber = 'EMA' + runId
    * def poLineNumber = poNumber + '-1'
    * def v = call createOrganization { id: '#(orgId)', code: '#(orgName)', name: '#(orgName)', isVendor: true }
    * def ediEmail = ediEmailOf(orderingTemplateId)
    * def v = call createOrderingEmailConfig { configId: '#(configId)', configName: 'EMAIL_EDI', vendorId: '#(orgId)', fileFormat: 'EDI', ediEmail: '#(ediEmail)' }
    * def line = call createOpenOrderLine { orgId: '#(orgId)', poNumber: '#(poNumber)', poLineNumber: '#(poLineNumber)' }

    # 2. Run the config for the PO line
    * def run = call executeConfig { configId: '#(configId)', poLineIds: ['#(line.poLineId)'] }
    * def result = call waitForJob { jobId: '#(run.jobId)' }
    * match result.job.status == 'SUCCESSFUL'

    # 3. The email mod-email got for the job
    * def result = call getEmailByJobId { jobId: '#(run.jobId)' }
    * def email = result.email
    * match email.from == emailFrom
    * match email.to == emailTo
    * match email.bcc contains only emailBcc
    * match email.header == 'Order ' + poNumber
    * match email.body == 'Vendor: ' + orgName + '|' + poLineNumber + ':Claiming Test package;'
    * match email.outputFormat == 'text/html'
    * match email.attachments == '#[1]'
    * match email.attachments[0].contentType == 'application/EDIFACT'
    * match email.attachments[0].name == '#regex .+\\.edi'
    * def file = decodeBase64(email.attachments[0].data)
    * match file contains 'UNH+'
    * match file contains poLineNumber
    * match email.status == expectedStatus

    # 4. Delivered message in Mailpit (only with mailpitUrl)
    * def expectedBody = 'Vendor: ' + orgName + '|' + poLineNumber + ':Claiming Test package;'
    * verifyMailpit({ subjectToken: poNumber, subject: 'Order ' + poNumber, body: expectedBody, fileExtension: 'edi', fileContains: [ 'UNH+', poLineNumber ], from: emailFrom, to: emailTo, bcc: emailBcc })


  @Positive
  Scenario: Orders export as CSV sent by email
    * def orgId = call uuid
    * def orgName = 'EMAILORG2' + runId
    * def configId = call uuid
    * def poNumber = 'EMB' + runId
    * def poLineNumber = poNumber + '-1'
    * def v = call createOrganization { id: '#(orgId)', code: '#(orgName)', name: '#(orgName)', isVendor: true }
    * def ediEmail = ediEmailOf(orderingTemplateId)
    * def v = call createOrderingEmailConfig { configId: '#(configId)', configName: 'EMAIL_CSV', vendorId: '#(orgId)', fileFormat: 'CSV', ediEmail: '#(ediEmail)' }
    * def line = call createOpenOrderLine { orgId: '#(orgId)', poNumber: '#(poNumber)', poLineNumber: '#(poLineNumber)' }

    * def run = call executeConfig { configId: '#(configId)', poLineIds: ['#(line.poLineId)'] }
    * def result = call waitForJob { jobId: '#(run.jobId)' }
    * match result.job.status == 'SUCCESSFUL'

    * def result = call getEmailByJobId { jobId: '#(run.jobId)' }
    * def email = result.email
    * match email.header == 'Order ' + poNumber
    * match email.body == 'Vendor: ' + orgName + '|' + poLineNumber + ':Claiming Test package;'
    * match email.attachments == '#[1]'
    * match email.attachments[0].contentType == 'text/csv'
    * match email.attachments[0].name == '#regex .+\\.csv'
    * match decodeBase64(email.attachments[0].data) contains poLineNumber
    * match email.status == expectedStatus

    * def expectedBody = 'Vendor: ' + orgName + '|' + poLineNumber + ':Claiming Test package;'
    * verifyMailpit({ subjectToken: poNumber, subject: 'Order ' + poNumber, body: expectedBody, fileExtension: 'csv', fileContains: [ poLineNumber ], from: emailFrom, to: emailTo, bcc: emailBcc })


  @Positive
  Scenario: Claims export as EDI sent by email, claimed pieces as template tokens
    # 1. Vendor, Claims email config, late piece
    * def orgId = call uuid
    * def orgName = 'EMAILORG3' + runId
    * def configId = call uuid
    * def pieceId = call uuid
    * def poNumber = 'EMC' + runId
    * def poLineNumber = poNumber + '-1'
    * def externalNote = 'Please send soon ' + runId
    * def v = call createOrganization { id: '#(orgId)', code: '#(orgName)', name: '#(orgName)', isVendor: true }
    * def ediEmail = ediEmailOf(claimingTemplateId)
    * table configs
      | configId | configName       | vendorId | transmissionMethod | fileFormat | defaultAcquisitionMethods              | ediEmail | accountNoList    |
      | configId | "EMAIL_CLAIMS_1" | orgId    | "Email"            | "EDI"      | ["#(globalApprovalPlanAcqMethodId)"]   | ediEmail | ["EMAIL-ACC"]    |
    * def v = call createIntegrationDetails configs
    * table pieces
      | orgId | poNumber | poLineNumber | acqMethodId                   | pieceId | currentDate |
      | orgId | poNumber | poLineNumber | globalApprovalPlanAcqMethodId | pieceId | currentDate |
    * def v = call createLatePiece pieces

    # 2. Claim the piece with an external note
    Given path 'pieces/claim'
    And request { claimingPieceIds: ['#(pieceId)'], claimingInterval: 1, externalNote: '#(externalNote)' }
    When method POST
    Then status 201

    # 3. Job and email
    * def found = call findJobOfConfig { exportType: 'CLAIMS', configId: '#(configId)' }
    * def result = call waitForJob { jobId: '#(found.jobId)' }
    * match result.job.status == 'SUCCESSFUL'

    * def result = call getEmailByJobId { jobId: '#(found.jobId)' }
    * def email = result.email
    * match email.to == emailTo
    * match email.bcc contains only emailBcc
    * match email.header == 'Order ' + poNumber
    * def expectedBody = 'Vendor: ' + orgName + '|' + poLineNumber + ':' + piecePattern(externalNote) + ';'
    * match email.body == expectedBody
    * match email.attachments[0].contentType == 'application/EDIFACT'
    * match decodeBase64(email.attachments[0].data) contains poLineNumber
    * match email.status == expectedStatus

    * verifyMailpit({ subjectToken: poNumber, subject: 'Order ' + poNumber, body: expectedBody, fileExtension: 'edi', fileContains: [ 'UNH+', poLineNumber ], from: emailFrom, to: emailTo, bcc: emailBcc })


  @Positive
  Scenario: Claims export as CSV sent by email, two claimed pieces under one order line
    * def orgId = call uuid
    * def orgName = 'EMAILORG4' + runId
    * def configId = call uuid
    * def pieceId1 = call uuid
    * def pieceId2 = call uuid
    * def poNumber = 'EMD' + runId
    * def poLineNumber = poNumber + '-1'
    * def externalNote = 'Second claim ' + runId
    * def v = call createOrganization { id: '#(orgId)', code: '#(orgName)', name: '#(orgName)', isVendor: true }
    * def ediEmail = ediEmailOf(claimingTemplateId)
    * table configs
      | configId | configName       | vendorId | transmissionMethod | fileFormat | defaultAcquisitionMethods              | ediEmail | accountNoList    |
      | configId | "EMAIL_CLAIMS_2" | orgId    | "Email"            | "CSV"      | ["#(globalApprovalPlanAcqMethodId)"]   | ediEmail | ["EMAIL-ACC"]    |
    * def v = call createIntegrationDetails configs
    * def late = call createLatePiece { orgId: '#(orgId)', poNumber: '#(poNumber)', poLineNumber: '#(poLineNumber)', acqMethodId: '#(globalApprovalPlanAcqMethodId)', pieceId: '#(pieceId1)', currentDate: '#(currentDate)' }

    # Second late piece on the same PO line and title
    * def pieceId = pieceId2
    * def titleId = late.titleId
    * def poLineId = late.poLineId
    * def pieceData = read('classpath:thunderjet/mod-data-export-spring/features/samples/export-claims/piece.json')
    Given path 'orders/pieces'
    And request pieceData
    When method POST
    Then status 201

    Given path 'pieces/claim'
    And request { claimingPieceIds: ['#(pieceId1)', '#(pieceId2)'], claimingInterval: 1, externalNote: '#(externalNote)' }
    When method POST
    Then status 201

    * def found = call findJobOfConfig { exportType: 'CLAIMS', configId: '#(configId)' }
    * def result = call waitForJob { jobId: '#(found.jobId)' }
    * match result.job.status == 'SUCCESSFUL'

    # One order line with both pieces, in one email
    * def result = call getEmailByJobId { jobId: '#(found.jobId)' }
    * def email = result.email
    * def expectedBody = 'Vendor: ' + orgName + '|' + poLineNumber + ':' + piecePattern(externalNote) + piecePattern(externalNote) + ';'
    * match email.body == expectedBody
    * match email.attachments[0].contentType == 'text/csv'
    * match decodeBase64(email.attachments[0].data) contains poLineNumber
    * match email.status == expectedStatus

    * verifyMailpit({ subjectToken: poNumber, subject: 'Order ' + poNumber, body: expectedBody, fileExtension: 'csv', fileContains: [ poLineNumber ], from: emailFrom, to: emailTo, bcc: emailBcc })


  @Negative
  Scenario: Email config without a template fails the orders export job and sends no email
    * def orgId = call uuid
    * def orgName = 'EMAILORG5' + runId
    * def configId = call uuid
    * def poNumber = 'EME' + runId
    * def v = call createOrganization { id: '#(orgId)', code: '#(orgName)', name: '#(orgName)', isVendor: true }
    * def ediEmail = { emailFrom: '#(emailFrom)', emailTo: '#(emailTo)' }
    * def v = call createOrderingEmailConfig { configId: '#(configId)', configName: 'EMAIL_NO_TEMPLATE', vendorId: '#(orgId)', fileFormat: 'EDI', ediEmail: '#(ediEmail)' }
    * def line = call createOpenOrderLine { orgId: '#(orgId)', poNumber: '#(poNumber)', poLineNumber: '#(poNumber + "-1")' }

    * def run = call executeConfig { configId: '#(configId)', poLineIds: ['#(line.poLineId)'] }
    * def result = call waitForJob { jobId: '#(run.jobId)' }
    * match result.job.status == 'FAILED'
    * match result.job.errorDetails contains 'emailTemplate'
    * def count = call countEmailsByJobId { jobId: '#(run.jobId)' }
    * match count.total == 0


  @Negative
  Scenario: Email config with an unknown template fails the orders export job and sends no email
    * def orgId = call uuid
    * def orgName = 'EMAILORG6' + runId
    * def configId = call uuid
    * def unknownTemplateId = call uuid
    * def poNumber = 'EMF' + runId
    * def v = call createOrganization { id: '#(orgId)', code: '#(orgName)', name: '#(orgName)', isVendor: true }
    * def ediEmail = ediEmailOf(unknownTemplateId)
    * def v = call createOrderingEmailConfig { configId: '#(configId)', configName: 'EMAIL_UNKNOWN_TEMPLATE', vendorId: '#(orgId)', fileFormat: 'EDI', ediEmail: '#(ediEmail)' }
    * def line = call createOpenOrderLine { orgId: '#(orgId)', poNumber: '#(poNumber)', poLineNumber: '#(poNumber + "-1")' }

    * def run = call executeConfig { configId: '#(configId)', poLineIds: ['#(line.poLineId)'] }
    * def result = call waitForJob { jobId: '#(run.jobId)' }
    * match result.job.status == 'FAILED'
    * match result.job.errorDetails contains 'Failed to retrieve the email template'
    * def count = call countEmailsByJobId { jobId: '#(run.jobId)' }
    * match count.total == 0


  @Negative
  Scenario: Unreachable SMTP server - email stored as FAILURE, export job still SUCCESSFUL
    # Known gap: mod-email answers 200 also when sending fails, so the worker can't tell and the job
    # ends SUCCESSFUL. This scenario pins today's behaviour; change it when the gap is fixed.
    # It changes the tenant's SMTP setting, so it must stay the last scenario.
    * def v = call setSmtp { host: '127.0.0.1', port: 1 }

    * def orgId = call uuid
    * def orgName = 'EMAILORG7' + runId
    * def configId = call uuid
    * def poNumber = 'EMG' + runId
    * def v = call createOrganization { id: '#(orgId)', code: '#(orgName)', name: '#(orgName)', isVendor: true }
    * def ediEmail = ediEmailOf(orderingTemplateId)
    * def v = call createOrderingEmailConfig { configId: '#(configId)', configName: 'EMAIL_SMTP_DOWN', vendorId: '#(orgId)', fileFormat: 'EDI', ediEmail: '#(ediEmail)' }
    * def line = call createOpenOrderLine { orgId: '#(orgId)', poNumber: '#(poNumber)', poLineNumber: '#(poNumber + "-1")' }

    * def run = call executeConfig { configId: '#(configId)', poLineIds: ['#(line.poLineId)'] }
    * def result = call waitForJob { jobId: '#(run.jobId)' }
    * match result.job.status == 'SUCCESSFUL'

    * def result = call getEmailByJobId { jobId: '#(run.jobId)' }
    * match result.email.status == 'FAILURE'
    * match result.email.message == '#string'
    * match result.email.header == 'Order ' + poNumber
