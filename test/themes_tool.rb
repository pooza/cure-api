require 'webmock'

module CureAPI
  # ⚠ GAS へ実通信しない。作品の一覧は fixture（`TestCase`）、主題歌はここで返す。
  class ThemesToolTest < TestCase
    include WebMock::API

    URL = 'https://script.google.test/macros/s/themes/exec'.freeze

    RECORDS = [
      {'series' => 'dokidoki', 'role' => 'ED', 'period' => '第27話 - 第49話', 'title' => 'ラブリンク', 'singer' => '吉田仁美'},
      {'series' => 'dokidoki', 'role' => '挿入歌', 'period' => '多くの回', 'title' => '〜SONGBIRD〜', 'singer' => '剣崎真琴'},
      {'series' => 'unmarked', 'role' => 'OP', 'period' => '', 'title' => 'DANZEN！ ふたりはプリキュア',
       'singer' => '五條真由美'},
    ].freeze

    def setup
      config['/gas/themes/url'] = URL
      stub_request(:get, "#{URL}?action=themes")
        .to_return(body: RECORDS.to_json, headers: {'Content-Type' => 'application/json'})
      @tool = Tool.create('themes')
    end

    def test_all
      themes = @tool.exec

      assert_equal(3, themes.size)
      assert_equal({series: 'dokidoki', role: 'ED', period: '第27話 - 第49話', title: 'ラブリンク', singer: '吉田仁美'},
        themes.first)
      assert_equal('application/json; charset=UTF-8', @tool.type)
    end

    def test_one_series
      assert_equal(['ラブリンク', '〜SONGBIRD〜'], @tool.exec(['themes', 'dokidoki']).map {|v| v[:title]})
    end

    # ⚠ 曲がまだ無い作品（放送前の新作）は空配列。作品そのものが無いときの 404 と分ける。
    def test_series_without_themes_is_empty
      assert_equal([], @tool.exec(['themes', 'smile']))
    end

    def test_unknown_series_raises
      assert_raise Ginseng::NotFoundError do
        @tool.exec(['themes', 'hogefuga'])
      end
    end

    def test_unconfigured_url_is_a_config_error
      config['/gas/themes/url'] = 'REPLACE_ME_AFTER_CLASP_DEPLOY'

      assert_raise Ginseng::ConfigError do
        @tool.exec
      end
    end
  end
end
