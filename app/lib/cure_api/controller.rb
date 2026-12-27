module CureAPI
  class Controller < Sinatra::Base
    set :host_authorization, {permitted_hosts: []}

    INDEX_STYLE = <<~CSS.freeze
      body { font-family: sans-serif; max-width: 900px; margin: 2em auto; padding: 0 1em; }
      select { max-width: 100%; margin-left: 0.5em; }
      pre#result { background: #f4f4f4; padding: 1em; border-radius: 4px;
        overflow-x: auto; white-space: pre-wrap; word-break: break-word; display: none; }
      #endpoint-label { color: #666; font-size: 0.9em; }
    CSS

    INDEX_SCRIPT = <<~JS.freeze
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

    before do
      @renderer = Ginseng::Web::JSONRenderer.new
    end

    # ⚠⚠ **ルートに当たらなかったときに 200 を返さない。**`@renderer.status` の既定は
    # 200 なので、素通しにすると **Sinatra の 404 を 200 で上書きしてしまう**
    # （`/nonexistent` が「HTTP 200 ＋ `<h1>Not Found</h1>`」で返っていた）。
    #
    # ⚠ **利用側はステータスでしか失敗を判定できない。**実際に `pooza/makoto2` の
    # ゲストコーナーが、未実装の `/singers` の 200 を成功と受け取り、HTML を JSON として
    # 扱って**黙って 0 件**になった（2026-08-13）。
    after do
      content_type(@renderer.type) unless @raw_response
      # ルートが無ければ Sinatra が立てた 404 をそのまま通す。
      next if response.status == 404 && @renderer.status == 200
      status @renderer.status
    end

    # ⚠ **`not_found` ではなく `Sinatra::NotFound`。**前者は 404 全般に効くので、
    # `/girls/zzz` のように**ハンドラが自分で 404 を立てた応答の本文まで潰す**
    # （固有のメッセージが消えて原因が分からなくなる）。ここで拾いたいのは
    # **ルートに 1 つも当たらなかった場合だけ。**
    error Sinatra::NotFound do
      @raw_response = true
      content_type('application/json; charset=UTF-8')
      status 404
      return {error: "'#{request.path_info}' not found"}.to_json
    end

    get '/' do
      @raw_response = true
      content_type 'text/html; charset=UTF-8'
      return index_html
    end

    get '/girls' do
      tool = Tool.create('girls')
      @renderer.message = tool.all
      return @renderer.to_s
    end

    get '/girls/index' do
      tool = Tool.create('girls')
      @renderer.message = tool.index
      return @renderer.to_s
    end

    get '/girls/calendar' do
      tool = Tool.create('girls')
      @raw_response = true
      content_type 'text/calendar; charset=UTF-8'
      return tool.ical
    end

    get '/girls/:name' do
      tool = Tool.create('girls')
      @renderer.message = tool.girl(params[:name])
      return @renderer.to_s
    rescue Ginseng::NotFoundError => e
      @renderer.status = 404
      @renderer.message = {error: e.message}
      return @renderer.to_s
    end

    get '/series' do
      tool = Tool.create('series')
      @renderer.message = tool.all
      return @renderer.to_s
    end

    get '/series/index' do
      tool = Tool.create('series')
      @renderer.message = tool.index
      return @renderer.to_s
    end

    get '/series/:name' do
      tool = Tool.create('series')
      @renderer.message = tool.series(params[:name])
      return @renderer.to_s
    rescue Ginseng::NotFoundError => e
      @renderer.status = 404
      @renderer.message = {error: e.message}
      return @renderer.to_s
    end

    get '/singers' do
      tool = Tool.create('singers')
      @renderer.message = tool.all
      return @renderer.to_s
    end

    get '/singers/index' do
      tool = Tool.create('singers')
      @renderer.message = tool.index
      return @renderer.to_s
    end

    # ⚠ `/singers/index` より後に置かない。Sinatra は先に書いたルートが勝つので、
    # 逆にすると `index` という名前の歌手を探しに行く。
    get '/singers/:name' do
      tool = Tool.create('singers')
      @renderer.message = tool.singer(params[:name])
      return @renderer.to_s
    rescue Ginseng::NotFoundError => e
      @renderer.status = 404
      @renderer.message = {error: e.message}
      return @renderer.to_s
    end

    get '/themes' do
      tool = Tool.create('themes')
      @renderer.message = tool.all
      return @renderer.to_s
    end

    get '/themes/:series' do
      tool = Tool.create('themes')
      @renderer.message = tool.themes(params[:series])
      return @renderer.to_s
    rescue Ginseng::NotFoundError => e
      @renderer.status = 404
      @renderer.message = {error: e.message}
      return @renderer.to_s
    end

    get '/cast/calendar' do
      tool = Tool.create('cast')
      @raw_response = true
      content_type 'text/calendar; charset=UTF-8'
      return tool.ical
    end

    get '/help' do
      tool = Tool.create('help')
      @raw_response = true
      content_type 'text/plain; charset=UTF-8'
      return tool.exec
    end

    error do
      e = env['sinatra.error']
      @renderer.status = 500
      @renderer.message = {error: e.message}
      return @renderer.to_s
    end

    private

    def endpoint_picker(ep)
      return '' unless ep[:index]
      return %(<select data-index="#{ep[:index]}" aria-label="#{ep[:path]}" hidden disabled>) +
          '<option>読み込み中…</option></select>'
    end

    def index_html
      items = Tool.all.flat_map(&:endpoints).map do |ep|
        href = ep[:href] || ep[:path]
        %(<li><a href="#{href}" data-endpoint="#{ep[:path]}">#{ep[:path]}</a>) +
          "#{endpoint_picker(ep)} &mdash; #{ep[:description]}</li>"
      end.join("\n      ")
      <<~HTML
        <!DOCTYPE html>
        <html lang="ja">
        <head><meta charset="UTF-8"><title>#{Package.name}</title>
        <style>#{INDEX_STYLE}</style></head>
        <body>
        <h1>#{Package.name}</h1>
        <p>#{Package.full_name}</p>
        <h2>エンドポイント一覧</h2>
        <ul>#{items}</ul>
        <h2>結果 <span id="endpoint-label"></span></h2>
        <pre id="result"></pre>
        <script>#{INDEX_SCRIPT}</script>
        </body></html>
      HTML
    end
  end
end
