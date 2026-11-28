'use strict'

const SPREADSHEET_ID = '1FcDHFo8e_EB7aQLusXFuS5NGKqPVe2HjZgUoy-JLHo0'
const SHEET_NAME = '新辞書'

function doGet(e = {}) {
  const action = (e.parameter && e.parameter.action) || 'dic'
  switch (action) {
    case 'tags':
      return getTags()
    case 'pron':
    case 'pronunciations':
      return getByPronunciations()
    case 'dic':
    case 'dictionary':
    default:
      return getDictionary()
  }
}

function getJSON (data) {
  return ContentService
    .createTextOutput(JSON.stringify(data))
    .setMimeType(ContentService.MimeType.JSON)
}

// 新しいシート（読み・語・関連語）の行を返す。pooza/mulukhiya-toot-proxy#4953
// 載っている行はすべてタグになる。絞り込みはしない。
function getRows () {
  const sheet = SpreadsheetApp.openById(SPREADSHEET_ID).getSheetByName(SHEET_NAME)
  // ⚠ シートが無いことを黙って「0 件」にしない。
  if (!sheet) throw new Error('sheet "' + SHEET_NAME + '" not found')
  const rows = sheet.getDataRange().getValues()
  const keys = rows.splice(0, 1)[0].map(String)
  // ⚠ 見出しを変えたときも「0 件」にしない。
  ;['pronunciation', 'word', 'related_words'].forEach(key => {
    if (!keys.includes(key)) throw new Error('column "' + key + '" not found')
  })
  return rows.map(row => {
    const item = {}
    keys.forEach((key, i) => { item[key] = String(row[i]).trim() })
    return item
  }).filter(item => item.word !== '')
}

function splitList (value) {
  return value.split(',').map(v => v.trim()).filter(v => v !== '')
}

// モロヘイヤのタグ辞書（related 形式）。同じ語が 2 行あれば（読み違い）関連語をまとめる。
function getTags () {
  const output = {}
  getRows().forEach(item => {
    const related = splitList(item.related_words)
    output[item.word] = [...new Set([...(output[item.word] || []), ...related])]
  })
  return getJSON(output)
}

function getByPronunciations () {
  const convertKana = v => {
    return v
      .replace(/[\r\n\t\s]+/g, '')
      .replace(/[ぁ-ゖ]/g, match => String.fromCharCode(match.charCodeAt(0) + 0x60))
  }
  const fnv1a = v => {
    let h = 0x811c9dc5;
    for (let i = 0; i < v.length; i++) {
      h ^= v.charCodeAt(i);
      h = Math.imul(h, 0x01000193); // V8ランタイムで利用可
    }
    return (h >>> 0).toString(16);
  }
  const output = {}

  getRows().forEach(row => {
    const item = {word: row.word, pronunciation: row.pronunciation}
    if (!item.pronunciation) return
    item.word = item.word.replace(/(?<![!?])!(?![!?])/g, '！')
    item.pronunciation = convertKana(item.pronunciation)
    output[fnv1a(JSON.stringify(item))] = item
  })
  return getJSON(Object.values(output))
}

// 13 列の MeCab 形式（廃止予定）。外のサーバーが引いているので、古いシートのまま残す。
function getDictionary () {
  const sheet = SpreadsheetApp.getActiveSpreadsheet()
  const rows = sheet.getDataRange().getValues()
  const output = []
  rows.map(row => {
    const item = []
    row.map((val, i) => item.push(val))
    output.push(item)
  })
  return getJSON(output)
}
