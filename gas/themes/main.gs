'use strict'

// ⚠ シート名で取る（アクティブシートに依存しない）。→ gas/singers/main.gs
const SHEET_NAME = '主題歌'
const COLUMNS = ['series', 'role', 'period', 'title', 'singer']

function doGet() {
  return jsonOutput(getSheetRows())
}

function jsonOutput(data) {
  return ContentService.createTextOutput(JSON.stringify(data)).setMimeType(ContentService.MimeType.JSON)
}

function getSheetRows() {
  const sheet = SpreadsheetApp.getActive().getSheetByName(SHEET_NAME)
  // ⚠ シートや列が無いことを黙って「0 件」や空欄にしない。名前を変えたら気付けるようにする。
  if (!sheet) throw new Error('sheet "' + SHEET_NAME + '" not found')
  // 見えているとおりの文字で取る（話数の欄が日付や数に化けても、型が混ざらない）。
  const rows = sheet.getDataRange().getDisplayValues()
  const keys = rows.shift().map(key => key.trim())
  const missing = COLUMNS.filter(column => !keys.includes(column))
  if (missing.length) throw new Error('column not found: ' + missing.join(', '))
  return rows.map(row => {
    const item = {}
    COLUMNS.forEach(column => {
      item[column] = row[keys.indexOf(column)].trim()
    })
    return item
  }).filter(item => item.series != '' && item.title != '')
}
