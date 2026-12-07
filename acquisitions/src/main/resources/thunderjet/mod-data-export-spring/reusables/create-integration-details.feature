Feature: Create organization integration details
  # parameters: vendorId, tenantId?, configId?, configName?, transmissionMethod?, fileFormat?, accountNoList?, defaultAcquisitionMethods?, ftpFormat?, ediEmail?
  # Like ui-organizations, the transmission method decides the settings: "Email" creates the integration from
  # claims-export-config-email.json with ediEmail only (ediEmail required); every other method creates it from
  # claims-export-config.json with ediFtp only (ediEmail not allowed).
  # A call runs both scenarios; each one ends at once (karate.abort) when the transmission method isn't its own.
  # ediConfig depends on the file format: "EDI" gets the EDI codes and types, "CSV" only
  # defaultAcquisitionMethods (and accountNoList when given), as neither spring nor the worker needs more for CSV.

  Background:
    * url baseUrl
    * def samples = 'classpath:thunderjet/mod-data-export-spring/features/samples/export-claims/'

    * def tenantId = karate.get('tenantId', 'testTenant')
    * def configId = karate.get('configId', null)
    * def configName = karate.get('configName', 'testConfig')
    * def vendorId = karate.get('vendorId')
    * def transmissionMethod = karate.get('transmissionMethod', "File download")
    * def fileFormat = karate.get('fileFormat', "EDI")
    * def accountNoList = karate.get('accountNoList', null)
    * def defaultAcquisitionMethods = karate.get('defaultAcquisitionMethods', [globalPurchaseAcqMethodId])
    * def ediEmail = karate.get('ediEmail', null)
    * def isEmail = transmissionMethod == 'Email'

    * def ediConfig = { defaultAcquisitionMethods: '#(defaultAcquisitionMethods)' }
    * if (accountNoList != null) ediConfig.accountNoList = accountNoList
    * def ediCodes = { vendorEdiType: '31B/US-SAN', vendorEdiCode: 'VENDOR-EDI-CODE', libEdiType: '31B/US-SAN', libEdiCode: 'LIB-EDI-CODE' }
    * if (fileFormat == 'EDI') karate.set('ediConfig', karate.merge(ediConfig, ediCodes))


  @CreateFtpIntegration
  Scenario: createOrgIntegrationDetails with FTP settings
    * if (isEmail) karate.abort()
    * if (ediEmail != null) karate.fail('ediEmail is only allowed with transmissionMethod Email, not ' + transmissionMethod)

    * def ftpFormat = karate.get('ftpFormat', "FTP")
    * def ftpDirectory  = (ftpFormat == "FTP" ? "" : "/ftp") + "/files"
    * def serverAddress = (ftpFormat == "FTP" ? "" : "s") + ftpUrl
    * def claimsConfig = karate.read(samples + 'claims-export-config.json')
    * def config = karate.get('config', claimsConfig)

    * set config.tenantId = tenantId
    * set config.id = configId
    * set config.configName = configName
    * set config.exportTypeSpecificParameters.vendorEdiOrdersExportConfig.vendorId = vendorId
    * set config.exportTypeSpecificParameters.vendorEdiOrdersExportConfig.transmissionMethod = transmissionMethod
    * set config.exportTypeSpecificParameters.vendorEdiOrdersExportConfig.fileFormat = fileFormat
    * set config.exportTypeSpecificParameters.vendorEdiOrdersExportConfig.ediConfig = ediConfig
    * set config.exportTypeSpecificParameters.vendorEdiOrdersExportConfig.ediFtp.ftpFormat = ftpFormat
    * set config.exportTypeSpecificParameters.vendorEdiOrdersExportConfig.ediFtp.orderDirectory = ftpDirectory
    * set config.exportTypeSpecificParameters.vendorEdiOrdersExportConfig.ediFtp.serverAddress = serverAddress

    Given path 'data-export-spring/configs'
    And request config
    When method POST
    Then status 201


  @CreateEmailIntegration
  Scenario: createOrgIntegrationDetails with email settings
    * if (!isEmail) karate.abort()
    * if (ediEmail == null) karate.fail('transmissionMethod Email requires ediEmail')

    * def config = karate.read(samples + 'claims-export-config-email.json')

    * set config.tenantId = tenantId
    * set config.id = configId
    * set config.configName = configName
    * set config.exportTypeSpecificParameters.vendorEdiOrdersExportConfig.vendorId = vendorId
    * set config.exportTypeSpecificParameters.vendorEdiOrdersExportConfig.fileFormat = fileFormat
    * set config.exportTypeSpecificParameters.vendorEdiOrdersExportConfig.ediConfig = ediConfig
    * set config.exportTypeSpecificParameters.vendorEdiOrdersExportConfig.ediEmail = ediEmail

    Given path 'data-export-spring/configs'
    And request config
    When method POST
    Then status 201
