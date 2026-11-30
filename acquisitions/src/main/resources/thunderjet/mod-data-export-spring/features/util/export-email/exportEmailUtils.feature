@ignore
Feature: Helpers for the orders and claims export sent by email

  Background:
    * print karate.info.scenarioName
    * url baseUrl


  @CreateEmailTemplate
  Scenario: createEmailTemplate
    # parameters: templateId, templateHeader, templateBody
    * def templateDescription = 'Export email template ' + templateId
    * def template = read('classpath:thunderjet/mod-data-export-spring/features/samples/export-email/email-template.json')
    Given path 'templates'
    And request template
    When method POST
    Then status 201


  @CreateOrderingEmailConfig
  Scenario: createOrderingEmailConfig
    # parameters: configId, configName, vendorId, fileFormat, ediEmail, defaultAcquisitionMethods?
    # A default config, so the worker doesn't filter PO lines by vendor account
    * def defaultAcquisitionMethods = karate.get('defaultAcquisitionMethods', [globalApprovalPlanAcqMethodId])
    * def config = read('classpath:thunderjet/mod-data-export-spring/features/samples/export-email/orders-email-config.json')
    Given path 'data-export-spring/configs'
    And request config
    When method POST
    Then status 201


  @CreateOpenOrderLine
  Scenario: createOpenOrderLine
    # parameters: orgId, poNumber, poLineNumber
    # returns: orderId, poLineId
    # The PO line uses the Approval Plan acquisition method (export-claims/order-line.json)
    * def orderId = call uuid
    * def orderData = read('classpath:thunderjet/mod-data-export-spring/features/samples/export-claims/order.json')
    Given path 'orders/composite-orders'
    And request orderData
    When method POST
    Then status 201

    * def poLineId = call uuid
    * def poLineData = read('classpath:thunderjet/mod-data-export-spring/features/samples/export-claims/order-line.json')
    Given path 'orders/order-lines'
    And request poLineData
    When method POST
    Then status 201

    * def v = call openOrder { orderId: '#(orderId)' }


  @ExecuteConfig
  Scenario: executeConfig
    # parameters: configId, poLineIds
    # returns: jobId
    Given path 'data-export-spring/configs', configId, 'execute'
    And request { poLineIds: '#(poLineIds)' }
    When method POST
    Then status 201
    * def jobId = response.jobId


  @FindJobOfConfig
  Scenario: findJobOfConfig
    # parameters: exportType, configId
    # returns: jobId of the only job of the config
    * configure retry = { count: 12, interval: 5000 }
    * def jobsOfConfig = function(jobs) { return karate.filter(jobs, j => j.exportTypeSpecificParameters.vendorEdiOrdersExportConfig.exportConfigId == configId) }
    Given path 'data-export-spring/jobs'
    And param query = '(type==' + exportType + ')'
    And param limit = 1000
    And retry until jobsOfConfig(response.jobRecords).length > 0
    When method GET
    Then status 200
    * def jobs = jobsOfConfig(response.jobRecords)
    * match jobs == '#[1]'
    * def jobId = jobs[0].id


  @WaitForJob
  Scenario: waitForJob
    # parameters: jobId
    # returns: job (status SUCCESSFUL or FAILED)
    * configure retry = { count: 24, interval: 5000 }
    Given path 'data-export-spring/jobs', jobId
    And retry until response.status == 'SUCCESSFUL' || response.status == 'FAILED'
    When method GET
    Then status 200
    * def job = response


  @GetEmailByJobId
  Scenario: getEmailByJobId
    # parameters: jobId
    # returns: email (the one mod-email entry whose notificationId is the export job id)
    * configure retry = { count: 10, interval: 3000 }
    Given path 'email'
    And param query = 'notificationId==' + jobId
    And retry until response.totalRecords > 0
    When method GET
    Then status 200
    * match response.totalRecords == 1
    * def email = response.emailEntity[0]


  @CountEmailsByJobId
  Scenario: countEmailsByJobId
    # parameters: jobId
    # returns: total
    Given path 'email'
    And param query = 'notificationId==' + jobId
    When method GET
    Then status 200
    * def total = response.totalRecords


  @SetSmtp
  Scenario: setSmtp
    # parameters: host, port
    # Creates or replaces the tenant's SMTP setting. mod-email accepts it only with a non-blank
    # username and password, so dummy credentials are sent; loginOption DISABLED skips the SMTP AUTH.
    * def smtpValue =
      """
      {
        host: '#(host)',
        port: '#(port)',
        username: 'folio',
        password: 'folio',
        ssl: false,
        trustAll: true,
        loginOption: 'DISABLED',
        startTlsOptions: 'DISABLED',
        from: 'noreply@example.com'
      }
      """
    Given path 'email/settings'
    And param query = 'key==smtp-configuration'
    When method GET
    Then status 200
    * def existing = response.settings.length > 0 ? response.settings[0] : null

    * if (existing == null) karate.call('this:exportEmailUtils.feature@PostSmtp', { smtpValue: smtpValue })
    * if (existing != null) karate.call('this:exportEmailUtils.feature@PutSmtp', { smtpValue: smtpValue, settingId: existing.id })

  @PostSmtp
  Scenario: postSmtp
    * def settingId = call uuid
    Given path 'email/settings'
    And request { id: '#(settingId)', scope: 'mod-email', key: 'smtp-configuration', value: '#(smtpValue)' }
    When method POST
    Then status 201

  @PutSmtp
  Scenario: putSmtp
    # The collection GET omits the connection fields (MODEMAIL-135), so the version comes from the item GET
    Given path 'email/settings', settingId
    When method GET
    Then status 200
    * def setting = response
    * set setting.value = smtpValue
    Given path 'email/settings', settingId
    And request setting
    When method PUT
    Then status 204


  @GetMailpitMessage
  Scenario: getMailpitMessage
    # parameters: subjectToken (unique text in the subject)
    # returns: message (Mailpit message: Subject, From, To, Bcc, Text, Attachments)
    * configure headers = null
    * configure retry = { count: 10, interval: 3000 }
    Given url mailpitUrl
    And path 'api/v1/search'
    And param query = 'subject:' + subjectToken
    And retry until response.messages_count > 0
    When method GET
    Then status 200
    * match response.messages_count == 1
    * def messageId = response.messages[0].ID

    Given url mailpitUrl
    And path 'api/v1/message', messageId
    When method GET
    Then status 200
    * def message = response

    # Attachment content as text
    Given url mailpitUrl
    And path 'api/v1/message', messageId, 'part', message.Attachments[0].PartID
    When method GET
    Then status 200
    * def attachmentText = new java.lang.String(responseBytes, 'UTF-8') + ''


  @VerifyMailpitMessage
  Scenario: verifyMailpitMessage
    # parameters: subjectToken, subject, body, fileExtension, fileContains (list), from, to, bcc (list)
    * def received = call read('this:exportEmailUtils.feature@GetMailpitMessage') { subjectToken: '#(subjectToken)' }
    * def message = received.message
    * match message.Subject == subject
    * match message.From.Address == from
    * match message.To[0].Address == to
    * match karate.map(message.Bcc, x => x.Address) contains only bcc
    # HTML-only email: depending on the Mailpit version the body is in HTML only or also in Text
    * match (message.Text + ' ' + message.HTML) contains body
    * match message.Attachments == '#[1]'
    * def fileNamePattern = '#regex .+\\.' + fileExtension
    * match message.Attachments[0].FileName == fileNamePattern
    * def missing = karate.filter(fileContains, x => !received.attachmentText.includes(x))
    * match missing == []

