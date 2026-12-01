// Helpers shared by the MARC byte-position features (FAT-29029; TestRail C1632081, C1632082, C1632083).
// Usage: * def h = call read('classpath:corsair/<module>/features/util/marc-positions/marc-positions-helpers.js')
// Karate detaches each returned function from this file's scope, so every helper is self-contained and none calls
// another one.
function fn() {
  // Wraps an FQL query in $and with an ID filter (the cases' "narrowing rule"), so only seeded records can match.
  // A query that is itself an $and is merged rather than nested.
  function narrow(query, idField, ids) {
    var idCondition = {};
    idCondition[idField] = { '$in': ids };
    var conditions = query['$and'] ? query['$and'].slice() : [query];
    conditions.push(idCondition);
    return JSON.stringify({ '$and': conditions });
  }

  // Seeded-record labels (R1, A3, F1, ...) for each result row, sorted. Duplicated rows stay duplicated, so this can be
  // compared exactly against the expected record set and row count.
  function recordsOf(rows, idField, idsByLabel) {
    var labels = {};
    Object.keys(idsByLabel).forEach(function (label) { labels[idsByLabel[label]] = label; });
    return (rows || []).map(function (row) {
      var id = row[idField];
      return labels[id] || ('UNEXPECTED:' + id);
    }).sort();
  }

  function sorted(list) {
    return list.slice().sort();
  }

  // The first result row for a seeded record, or null.
  function rowOf(rows, idField, idsByLabel, label) {
    var id = idsByLabel[label];
    var found = (rows || []).filter(function (row) { return row[idField] == id; });
    return found.length > 0 ? found[0] : null;
  }

  // { label: <value of column> } for the given labels, for comparing a column across several records at once.
  function columnOf(rows, idField, idsByLabel, column, labelList) {
    var out = {};
    labelList.forEach(function (label) {
      var found = (rows || []).filter(function (row) { return row[idField] == idsByLabel[label]; });
      out[label] = found.length == 0 ? 'NO ROW' : found[0][column];
    });
    return out;
  }

  // Seed records carry their case label (R1-R7, A1-A6) as the 4th word of 245 $a / 100 $a:
  // "FAT-29029 byte positions R1 Baseline".
  function seedLabel(content, tag) {
    var value = null;
    (content.fields || []).forEach(function (field) {
      if (value == null && field[tag] && field[tag].subfields) {
        field[tag].subfields.forEach(function (subfield) {
          if (value == null && subfield.a != null) value = subfield.a;
        });
      }
    });
    if (value == null || value.indexOf('FAT-29029 byte positions ') != 0) return null;
    return value.split(' ')[3];
  }

  // Minimal RFC 4180 parser for the Lists export: strips the UTF-8 BOM, handles quoted cells, drops blank lines.
  function parseCsv(text) {
    if (text.charCodeAt(0) == 0xFEFF) text = text.substring(1);
    var rows = [], row = [], cell = '', quoted = false;
    for (var i = 0; i < text.length; i++) {
      var c = text.charAt(i);
      if (quoted) {
        if (c == '"' && text.charAt(i + 1) == '"') { cell += '"'; i++; }
        else if (c == '"') { quoted = false; }
        else { cell += c; }
      } else if (c == '"') {
        quoted = true;
      } else if (c == ',') {
        row.push(cell); cell = '';
      } else if (c == '\n' || c == '\r') {
        if (c == '\r' && text.charAt(i + 1) == '\n') i++;
        row.push(cell); rows.push(row); row = []; cell = '';
      } else {
        cell += c;
      }
    }
    if (cell != '' || row.length > 0) { row.push(cell); rows.push(row); }
    return rows.filter(function (r) { return !(r.length == 1 && r[0] == ''); });
  }

  // Turns a parsed CSV into { header: [...], byLabel: { R1: { <header>: <cell> } }, labels: [sorted labels] },
  // keyed by the seeded record each row belongs to (found through the ID column named by idHeaderIndex).
  function csvByRecord(rows, idHeaderIndex, idsByLabel) {
    var labels = {};
    Object.keys(idsByLabel).forEach(function (label) { labels[idsByLabel[label]] = label; });
    var header = rows[0], byLabel = {}, found = [];
    rows.slice(1).forEach(function (cells) {
      var label = labels[cells[idHeaderIndex]] || ('UNEXPECTED:' + cells[idHeaderIndex]);
      var record = {};
      // Indexed loop: rows may arrive as Java lists, whose forEach does not pass an index.
      for (var i = 0; i < header.length; i++) record[header[i]] = cells[i];
      byLabel[label] = record;
      found.push(label);
    });
    return { header: header, byLabel: byLabel, labels: found.sort() };
  }

  return {
    narrow: narrow,
    recordsOf: recordsOf,
    sorted: sorted,
    rowOf: rowOf,
    columnOf: columnOf,
    seedLabel: seedLabel,
    parseCsv: parseCsv,
    csvByRecord: csvByRecord
  };
}
