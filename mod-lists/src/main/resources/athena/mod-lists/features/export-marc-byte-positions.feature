@parallel=false
Feature: Export lists with MARC byte-position columns to CSV

  # FAT-29029: the Lists export steps of TestRail C1632081 (step 28), C1632083 (step 11) and C1632082 (step 11).
  # The query steps of the same cases are in mod-fqm-manager query/marc-byte-positions-*.feature.
  # Seed data: marc_bib_records_ldr_006-008.mrc (R1-R7), F1 (an instance with no MARC record), and
  # marc_authority_records_ldr_008.mrc (A1-A6, deleted after their scenario). The 006/008 columns need MODFQMMGR-1224.
  #
  # Each list query is narrowed to the seeded records. The export also includes the record's ID column so each CSV row
  # can be matched to its seed record; the ID is the first CSV column because entity-type columns come before the
  # MARC columns.

  Background:
    * url baseUrl
    * callonce login testUser
    * configure headers = { 'Content-Type': 'application/json', 'x-okapi-token': '#(okapitoken)', 'x-okapi-tenant': '#(testTenant)', 'Accept': '*/*' }
    * def util = 'classpath:athena/mod-lists/features/util/marc-positions/'
    * def seed = callonce read(util + 'seed-marc-positions.feature@SeedBibs')
    * def folio = callonce read(util + 'seed-marc-positions.feature@SeedFolioInstance')
    * def h = call read(util + 'marc-positions-helpers.js')

    # Creates and refreshes the list, exports the given fields, and returns the CSV keyed by seed record.
    * def exportCsv =
      """
      function(entityTypeId, query, idField, ids, fields, isPrivate) {
        var listRequest = {
          name: 'FAT-29029 byte positions ' + random_string() + randomMillis(),
          description: 'FAT-29029 byte positions',
          entityTypeId: entityTypeId,
          fqlQuery: h.narrow(query, idField, karate.valuesOf(ids)),
          fields: fields,
          isActive: true,
          isPrivate: isPrivate
        };
        var exported = karate.call('classpath:athena/mod-lists/features/util/export-list.feature', { listRequest: listRequest, fields: fields });
        var downloaded = karate.call('classpath:athena/mod-lists/features/util/download-export.feature', { listId: exported.listId, exportId: exported.exportId });
        return h.csvByRecord(h.parseCsv(downloaded.csvText), 0, ids);
      }
      """
    # The CSV cells under the given headers, per seed record.
    * def cells =
      """
      function(csv, headers) {
        var out = {};
        csv.labels.forEach(function(label) {
          var row = {};
          headers.forEach(function(header) { row[header] = csv.byLabel[label][header]; });
          out[label] = row;
        });
        return out;
      }
      """

  @C1632081
  Scenario: C1632081 step 28 - Export simple_srs_record leader, 008 and 006 positions to CSV
    * configure continueOnStepFailure = { enabled: true, continueAfter: false, keywords: ['match'] }
    * def ids = seed.bibIds
    * def csv = exportCsv('d5449a05-fd57-45e5-9383-ea615246f6f9', { "marc_ldr_p06": { "$eq": "a" } }, 'external_id', ids, ['external_id', 'marc_ldr_p06', 'marc_008_p35_37', 'marc_006_p00'], false)

    # 6 data rows: R7 has m at LDR/06
    * match csv.labels == ['R1', 'R2', 'R3', 'R4', 'R5', 'R6']
    * match csv.header contains ['MARC LDR/06', 'MARC 008/35-37', 'MARC 006/00']
    # R2's two 006 fields each return a value for 006/00 (the cell must hold two a's; the separator isn't asserted); blanks are \; a short or missing 008 is an empty cell
    * match cells(csv, ['MARC LDR/06', 'MARC 008/35-37', 'MARC 006/00']) ==
      """
      {
        R1: { 'MARC LDR/06': 'a', 'MARC 008/35-37': 'eng', 'MARC 006/00': 'a' },
        R2: { 'MARC LDR/06': 'a', 'MARC 008/35-37': 'fre', 'MARC 006/00': '#? _.replace(/[^a]/g, "") == "aa"' },
        R3: { 'MARC LDR/06': 'a', 'MARC 008/35-37': '\\\\\\', 'MARC 006/00': '' },
        R4: { 'MARC LDR/06': 'a', 'MARC 008/35-37': 'eng', 'MARC 006/00': '' },
        R5: { 'MARC LDR/06': 'a', 'MARC 008/35-37': '', 'MARC 006/00': '' },
        R6: { 'MARC LDR/06': 'a', 'MARC 008/35-37': '', 'MARC 006/00': '' }
      }
      """
    * configure continueOnStepFailure = false

  @C1632083
  Scenario: C1632083 step 11 - Export composite_instance_srs_bib leader, 008 and 006 positions to CSV
    * configure continueOnStepFailure = { enabled: true, continueAfter: false, keywords: ['match'] }
    * def ids = karate.merge(seed.bibIds, { F1: folio.folioInstanceId })
    * def csv = exportCsv('bce8ea43-1271-54ca-99ad-aa185e8b5b1b', { "marc_bib.marc_ldr_p06": { "$ne": "m" } }, 'instance.id', ids, ['instance.id', 'marc_bib.marc_ldr_p06', 'marc_bib.marc_008_p35_37', 'marc_bib.marc_006_p00'], false)

    # 7 data rows: R1-R6 and F1 (R7 has m at LDR/06)
    * match csv.labels == ['F1', 'R1', 'R2', 'R3', 'R4', 'R5', 'R6']
    * match csv.header contains ['MARC LDR/06', 'MARC 008/35-37', 'MARC 006/00']
    * match cells(csv, ['MARC LDR/06', 'MARC 008/35-37', 'MARC 006/00']) ==
      """
      {
        R1: { 'MARC LDR/06': 'a', 'MARC 008/35-37': 'eng', 'MARC 006/00': 'a' },
        R2: { 'MARC LDR/06': 'a', 'MARC 008/35-37': 'fre', 'MARC 006/00': '#? _.replace(/[^a]/g, "") == "aa"' },
        R3: { 'MARC LDR/06': 'a', 'MARC 008/35-37': '\\\\\\', 'MARC 006/00': '' },
        R4: { 'MARC LDR/06': 'a', 'MARC 008/35-37': 'eng', 'MARC 006/00': '' },
        R5: { 'MARC LDR/06': 'a', 'MARC 008/35-37': '', 'MARC 006/00': '' },
        R6: { 'MARC LDR/06': 'a', 'MARC 008/35-37': '', 'MARC 006/00': '' },
        F1: { 'MARC LDR/06': '', 'MARC 008/35-37': '', 'MARC 006/00': '' }
      }
      """
    * configure continueOnStepFailure = false

  @C1632082
  Scenario: C1632082 step 11 - Export composite_authority_details leader and 008 positions to CSV
    * def authoritySeed = call read(util + 'seed-marc-positions.feature@SeedAuthorities')
    * def ids = authoritySeed.authorityIds
    * configure afterScenario = function() { karate.call(util + 'seed-marc-positions.feature@DeleteAuthorities', { authorityIds: ids }) }
    * configure continueOnStepFailure = { enabled: true, continueAfter: false, keywords: ['match'] }

    # composite_authority_details allows cross-tenant queries, so its lists must be private.
    * def csv = exportCsv('04faac48-588d-41ac-8187-8309808f5f2b', { "marc_authority.marc_ldr_p05": { "$eq": "n" } }, 'authority.id', ids, ['authority.id', 'marc_authority.marc_ldr_p17_18', 'marc_authority.marc_008_p33'], true)

    # 5 data rows: A2 has c at LDR/05
    * match csv.labels == ['A1', 'A3', 'A4', 'A5', 'A6']
    * match csv.header contains ['MARC LDR/17-18', 'MARC 008/33']
    * match cells(csv, ['MARC LDR/17-18', 'MARC 008/33']) ==
      """
      {
        A1: { 'MARC LDR/17-18': 'nc', 'MARC 008/33': 'a' },
        A3: { 'MARC LDR/17-18': 'n\\', 'MARC 008/33': 'n' },
        A4: { 'MARC LDR/17-18': 'nc', 'MARC 008/33': 'a' },
        A5: { 'MARC LDR/17-18': 'nc', 'MARC 008/33': '' },
        A6: { 'MARC LDR/17-18': 'nc', 'MARC 008/33': '' }
      }
      """
    * configure continueOnStepFailure = false
