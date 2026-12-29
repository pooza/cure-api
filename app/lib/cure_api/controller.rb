module CureAPI
  class Controller < Sinatra::Base
    set :host_authorization, {permitted_hosts: []}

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
      return IndexPage.new.to_s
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
  end
end
