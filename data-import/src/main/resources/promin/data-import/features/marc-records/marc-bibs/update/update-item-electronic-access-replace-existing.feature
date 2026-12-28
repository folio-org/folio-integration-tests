Feature: Update Item Electronic access using "Delete all existing and add these" field mapping

  Background:
    * url baseUrl
    * call read('classpath:promin/data-import/global/auth.feature')
    * call read('classpath:promin/data-import/global/common-functions.feature')
    * def marcConverter = Java.type('test.java.MarcConverter')
    * configure retry = { interval: 5000, count: 30 }

  @C1554530
  Scenario: Existing Item has 1 Electronic access value and incoming record has 2 values
    * def runId = epoch + randomString(5)
    * def oclcNumber = '(OCoLC)' + epoch
    * def itemBarcode = 'C1554530br' + runId

    # Value the Item has before the import, unrelated to the incoming ones
    * def legacyElectronicAccess =
      """
      [
        {
          "relationshipId": "f5d0068e-6272-458e-8a81-b85e7b9a14aa",
          "uri": "https://example.org/legacy-access",
          "publicNote": "Legacy access"
        }
      ]
      """

    # Create MARC bib, Holdings and Item with 1 Electronic access value
    * def existingRecord =
      """
      {
        "leader": "00714cam a2200205 a 4500",
        "fields": [
          { "001": "#('C1554530' + runId)" },
          { "008": "020805s2002    nyu    j      000 1 eng  " },
          { "035": { "ind1": " ", "ind2": " ", "subfields": [ { "a": "#(oclcNumber)" } ] } },
          { "245": { "ind1": " ", "ind2": " ", "subfields": [ { "a": "C1554530 Instance" } ] } }
        ]
      }
      """
    * def existingFileName = 'C1554530-existing-' + runId
    * def existingBinary = marcConverter.convertJsonStringToBinary(JSON.stringify(existingRecord))
    * javaWriteData.writeByteArrayToFile(existingBinary, 'target/' + existingFileName + '.mrc')
    Given call read(utilFeature + '@ImportRecord') { fileName: '#(existingFileName)', jobName: 'createInstance', filePathFromSourceRoot: '#("file:target/" + existingFileName + ".mrc")' }
    Then match jobExecution.status == 'COMMITTED'

    Given path 'source-storage/source-records'
    And param recordType = 'MARC_BIB'
    And param snapshotId = jobExecutionId
    And headers headersUser
    And retry until response.totalRecords == 1 && karate.get('response.sourceRecords[0].externalIdsHolder.instanceId') != null
    When method GET
    Then status 200
    * def instanceId = response.sourceRecords[0].externalIdsHolder.instanceId

    Given path 'holdings-storage/holdings'
    And headers headersUser
    And request
      """
      {
        "instanceId": "#(instanceId)",
        "sourceId": "dc3fa469-d5e2-4b59-85d1-8b826e3219cf",
        "permanentLocationId": "fcd64ce1-6995-48f0-840e-89ffa2288371"
      }
      """
    When method POST
    Then status 201
    * def holdingsId = $.id
    * def holdingsHrid = $.hrid

    Given path 'item-storage/items'
    And headers headersUser
    And request
      """
      {
        "holdingsRecordId": "#(holdingsId)",
        "barcode": "#(itemBarcode)",
        "status": { "name": "Available" },
        "materialTypeId": "1a54b431-2e4f-452d-9cae-9cee66c9a892",
        "permanentLoanTypeId": "2b94c631-fca9-4892-a730-03ee529ffe27",
        "electronicAccess": "#(legacyElectronicAccess)"
      }
      """
    When method POST
    Then status 201
    * def itemId = $.id

    Given path 'inventory/items', itemId
    And headers headersUser
    When method GET
    Then status 200
    And match response.electronicAccess == legacyElectronicAccess

    # Create MARC-to-Item mapping profile, Electronic access - "Delete all existing and add these"
    Given path 'data-import-profiles/mappingProfiles'
    And headers headersUser
    And request
      """
      {
        "profile": {
          "name": "#('C1554530: Update item electronic access ' + runId)",
          "incomingRecordType": "MARC_BIBLIOGRAPHIC",
          "existingRecordType": "ITEM",
          "description": "",
          "mappingDetails": {
            "name": "item",
            "recordType": "ITEM",
            "mappingFields": [
              {
                "name": "electronicAccess",
                "enabled": true,
                "path": "item.electronicAccess[]",
                "value": "",
                "subfields": [
                  {
                    "order": 0,
                    "path": "item.electronicAccess[]",
                    "fields": [
                      {
                        "name": "relationshipId",
                        "enabled": true,
                        "path": "item.electronicAccess[].relationshipId",
                        "value": "\"Resource\"",
                        "acceptedValues": {
                          "f5d0068e-6272-458e-8a81-b85e7b9a14aa": "Resource"
                        }
                      },
                      {
                        "name": "uri",
                        "enabled": true,
                        "path": "item.electronicAccess[].uri",
                        "value": "856$u"
                      },
                      {
                        "name": "publicNote",
                        "enabled": true,
                        "path": "item.electronicAccess[].publicNote",
                        "value": "856$z"
                      }
                    ]
                  }
                ],
                "repeatableFieldAction": "EXCHANGE_EXISTING"
              }
            ]
          }
        },
        "addedRelations": [],
        "deletedRelations": []
      }
      """
    When method POST
    Then status 201
    * def mappingProfileId = $.id

    # Create action profile for UPDATE Item
    * def mappingProfileEntityId = mappingProfileId
    * def profileAction = 'UPDATE'
    * def folioRecord = 'ITEM'
    * def folioRecordNameAndDescription = 'C1554530: update Item ' + runId
    Given path 'data-import-profiles/actionProfiles'
    And headers headersUser
    And request read(samplePath + 'samples_for_upload/create_action_profile.json')
    When method POST
    Then status 201
    * def actionProfileId = $.id

    # Create match profile: MARC bib 035 $a match
    * def matchProfileName = 'C1554530: MARC bib 035 $a match ' + runId
    * def recordType = 'MARC_BIBLIOGRAPHIC'
    * def incomeField = '035'
    * def existingField = '035'
    * def incomeSubField = 'a'
    * def existingSubField = 'a'
    * def ind1 = '*'
    * def ind2 = '*'
    Given path 'data-import-profiles/matchProfiles'
    And headers headersUser
    And request read(samplePath + 'profiles/match-profile.json')
    When method POST
    Then status 201
    * def bibMatchProfileId = $.id

    # Create match profile: Holdings sub-match by HRID
    Given path 'data-import-profiles/matchProfiles'
    And headers headersUser
    And request
      """
      {
        "profile": {
          "name": "#('C1554530: Holdings sub-match by HRID ' + runId)",
          "description": "",
          "incomingRecordType": "STATIC_VALUE",
          "existingRecordType": "HOLDINGS",
          "matchDetails": [
            {
              "incomingRecordType": "STATIC_VALUE",
              "incomingMatchExpression": {
                "staticValueDetails": {
                  "staticValueType": "TEXT",
                  "text": "#(holdingsHrid)",
                  "number": "",
                  "exactDate": "",
                  "fromDate": "",
                  "toDate": ""
                },
                "dataValueType": "STATIC_VALUE"
              },
              "existingRecordType": "HOLDINGS",
              "existingMatchExpression": {
                "fields": [
                  { "label": "field", "value": "holdingsrecord.hrid" }
                ],
                "dataValueType": "VALUE_FROM_RECORD"
              },
              "matchCriterion": "EXACTLY_MATCHES"
            }
          ]
        },
        "addedRelations": [],
        "deletedRelations": []
      }
      """
    When method POST
    Then status 201
    * def holdingsMatchProfileId = $.id

    # Create match profile: Item sub-match by Barcode
    Given path 'data-import-profiles/matchProfiles'
    And headers headersUser
    And request
      """
      {
        "profile": {
          "name": "#('C1554530: Item sub-match by Barcode ' + runId)",
          "description": "",
          "incomingRecordType": "STATIC_VALUE",
          "existingRecordType": "ITEM",
          "matchDetails": [
            {
              "incomingRecordType": "STATIC_VALUE",
              "incomingMatchExpression": {
                "staticValueDetails": {
                  "staticValueType": "TEXT",
                  "text": "#(itemBarcode)",
                  "number": "",
                  "exactDate": "",
                  "fromDate": "",
                  "toDate": ""
                },
                "dataValueType": "STATIC_VALUE"
              },
              "existingRecordType": "ITEM",
              "existingMatchExpression": {
                "fields": [
                  { "label": "field", "value": "item.barcode" }
                ],
                "dataValueType": "VALUE_FROM_RECORD"
              },
              "matchCriterion": "EXACTLY_MATCHES"
            }
          ]
        },
        "addedRelations": [],
        "deletedRelations": []
      }
      """
    When method POST
    Then status 201
    * def itemMatchProfileId = $.id

    # Create job profile: 035 $a match > Holdings sub-match > Item sub-match > update Item
    Given path 'data-import-profiles/jobProfiles'
    And headers headersUser
    And request
      """
      {
        "profile": {
          "name": "#('C1554530: Update item electronic access ' + runId)",
          "description": "",
          "dataType": "MARC"
        },
        "addedRelations": [
          {
            "masterProfileId": null,
            "masterProfileType": "JOB_PROFILE",
            "detailProfileId": "#(bibMatchProfileId)",
            "detailProfileType": "MATCH_PROFILE",
            "order": 0
          },
          {
            "masterProfileId": "#(bibMatchProfileId)",
            "masterProfileType": "MATCH_PROFILE",
            "detailProfileId": "#(holdingsMatchProfileId)",
            "detailProfileType": "MATCH_PROFILE",
            "order": 0,
            "reactTo": "MATCH"
          },
          {
            "masterProfileId": "#(holdingsMatchProfileId)",
            "masterProfileType": "MATCH_PROFILE",
            "detailProfileId": "#(itemMatchProfileId)",
            "detailProfileType": "MATCH_PROFILE",
            "order": 0,
            "reactTo": "MATCH"
          },
          {
            "masterProfileId": "#(itemMatchProfileId)",
            "masterProfileType": "MATCH_PROFILE",
            "detailProfileId": "#(actionProfileId)",
            "detailProfileType": "ACTION_PROFILE",
            "order": 0,
            "reactTo": "MATCH"
          }
        ],
        "deletedRelations": []
      }
      """
    When method POST
    Then status 201
    * def jobProfileId = $.id

    # Build incoming MARC file with 2 Electronic access values
    * def incomingRecord =
      """
      {
        "leader": "00714cam a2200205 a 4500",
        "fields": [
          { "001": "#('incoming' + runId)" },
          { "008": "020805s2002    nyu    j      000 1 eng  " },
          { "035": { "ind1": " ", "ind2": " ", "subfields": [ { "a": "#(oclcNumber)" } ] } },
          { "245": { "ind1": " ", "ind2": " ", "subfields": [ { "a": "C1554530 Instance" } ] } },
          {
            "856": {
              "ind1": "4",
              "ind2": "0",
              "subfields": [
                { "u": "https://doi.org/10.7551/mitpress/15746.001.0001?locatt=mode:legacy" },
                { "z": "MIT Open Access ebooks" }
              ]
            }
          },
          {
            "856": {
              "ind1": "4",
              "ind2": "0",
              "subfields": [
                { "u": "https://argo.library.okstate.edu/login?url=https://doi.org/10.7551/mitpress/15746.001.0001?locatt=mode:legacy" },
                { "z": "MIT ebooks" }
              ]
            }
          }
        ]
      }
      """
    * def incomingFileName = 'C1554530-incoming-' + runId
    * def binary = marcConverter.convertJsonStringToBinary(JSON.stringify(incomingRecord))
    * javaWriteData.writeByteArrayToFile(binary, 'target/' + incomingFileName + '.mrc')

    # Import the file
    Given call read(utilFeature + '@ImportRecord') { fileName: '#(incomingFileName)', jobName: 'customJob', filePathFromSourceRoot: '#("file:target/" + incomingFileName + ".mrc")' }
    Then match jobExecution.status == 'COMMITTED'
    And match jobExecution.uiStatus == 'RUNNING_COMPLETE'

    # Verify Item is reported as updated in the job log
    Given path 'metadata-provider/jobLogEntries', jobExecutionId
    And headers headersUser
    And retry until karate.get('response.entries[0].relatedItemInfo[0].actionStatus') != null
    When method GET
    Then status 200
    And match response.entries == '#[1]'
    And match response.entries[0].relatedItemInfo[0].actionStatus == 'UPDATED'
    And match response.entries[0].relatedItemInfo[0].id == itemId
    And match response.entries[0].relatedItemInfo[0].error == ''
    # Entry-level error is omitted when the log has no source record action
    And match karate.get('response.entries[0].error', '') == ''

    # Verify the legacy value is gone and Item has exactly the 2 incoming Electronic access values
    * def expectedElectronicAccess =
      """
      [
        {
          "relationshipId": "f5d0068e-6272-458e-8a81-b85e7b9a14aa",
          "uri": "https://doi.org/10.7551/mitpress/15746.001.0001?locatt=mode:legacy",
          "publicNote": "MIT Open Access ebooks"
        },
        {
          "relationshipId": "f5d0068e-6272-458e-8a81-b85e7b9a14aa",
          "uri": "https://argo.library.okstate.edu/login?url=https://doi.org/10.7551/mitpress/15746.001.0001?locatt=mode:legacy",
          "publicNote": "MIT ebooks"
        }
      ]
      """
    Given path 'inventory/items', itemId
    And headers headersUser
    When method GET
    Then status 200
    And match response.electronicAccess == expectedElectronicAccess
