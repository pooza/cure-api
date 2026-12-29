module CureAPI
  # `GET /` のエンドポイント一覧。パスと説明は各 Tool の `endpoints` から引く。
  class IndexPage
    STYLE = <<~CSS.freeze
      body { font-family: sans-serif; max-width: 900px; margin: 2em auto; padding: 0 1em; }
      select { max-width: 100%; margin-left: 0.5em; }
      pre#result { background: #f4f4f4; padding: 1em; border-radius: 4px;
        overflow-x: auto; white-space: pre-wrap; word-break: break-word; display: none; }
      #endpoint-label { color: #666; font-size: 0.9em; }
    CSS

    SCRIPT = <<~JS.freeze
      let currentRequest = 0
      async function preview(link) {
        const request = ++currentRequest
        const result = document.getElementById('result')
        const url = document.createElement('a')
        url.href = link.href
        url.target = '_blank'
        url.textContent = link.href
        document.getElementById('endpoint-label').replaceChildren(url)
        result.style.display = 'block'
        result.textContent = 'Loading...'
        try {
          const res = await fetch(link.href)
          const text = await res.text()
          if (request !== currentRequest) return
          const ct = res.headers.get('content-type') || ''
          result.textContent = ct.includes('json')
            ? JSON.stringify(JSON.parse(text), null, 2) : text
        } catch (err) {
          if (request === currentRequest) result.textContent = 'Error: ' + err.message
        }
      }

      const indexes = new Map()
      async function loadPicker(select) {
        const index = select.dataset.index
        const link = select.closest('li').querySelector('a')
        select.hidden = false
        try {
          if (!indexes.has(index)) {
            indexes.set(index, fetch(index).then(res => {
              if (!res.ok) throw new Error(res.status)
              return res.json()
            }))
          }
          const names = await indexes.get(index)
          if (!names.length) throw new Error('empty index')
          select.replaceChildren(new Option('選択してください', ''))
          names.forEach(name => select.add(new Option(name, name)))
          select.options[0].disabled = true
          select.selectedIndex = 0
          select.disabled = false
          select.addEventListener('change', () => {
            link.href = link.dataset.endpoint.split(':')[0] + encodeURIComponent(select.value)
            preview(link)
          })
        } catch {
          select.replaceChildren(new Option('一覧を取得できませんでした', ''))
        }
      }

      document.querySelectorAll('a[data-endpoint]').forEach(link => {
        link.addEventListener('click', event => {
          if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return
          event.preventDefault()
          preview(link)
        })
      })
      document.querySelectorAll('select[data-index]').forEach(loadPicker)
    JS

    def to_s
      items = Tool.all.flat_map(&:endpoints).map {|endpoint| item(endpoint)}.join("\n      ")
      return <<~HTML
        <!DOCTYPE html>
        <html lang="ja">
        <head><meta charset="UTF-8"><title>#{Package.name}</title>
        <style>#{STYLE}</style></head>
        <body>
        <h1>#{Package.name}</h1>
        <p>#{Package.full_name}</p>
        <h2>エンドポイント一覧</h2>
        <ul>#{items}</ul>
        <h2>結果 <span id="endpoint-label"></span></h2>
        <pre id="result"></pre>
        <script>#{SCRIPT}</script>
        </body></html>
      HTML
    end

    private

    def item(endpoint)
      path = endpoint[:path]
      link = %(<a href="#{endpoint[:href] || path}" data-endpoint="#{path}">#{path}</a>)
      return "<li>#{link}#{picker(endpoint)} &mdash; #{endpoint[:description]}</li>"
    end

    def picker(endpoint)
      return '' unless endpoint[:index]
      attributes = %(data-index="#{endpoint[:index]}" aria-label="#{endpoint[:path]}")
      return "<select #{attributes} hidden disabled><option>読み込み中…</option></select>"
    end
  end
end
