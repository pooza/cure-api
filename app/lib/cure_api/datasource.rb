module CureAPI
  class Datasource
    include Package
    include Singleton

    def girls
      @girls ||= fetch_girls.map {|record| Girl.new(record)}
    end

    def find_girl(name)
      name = name.to_s
      girls.find {|g| [name, "cure_#{name}"].include?(g.key)}
    end

    def series
      @series ||= fetch_series
    end

    def find_series(name)
      name = name.to_s
      series.find {|s| s[:key] == name}
    end

    # プリキュア歌手（「プリキュア歌手辞書」スプレッドシート）。
    #
    # ⚠ **`key` 列を持たないので、識別子は `name` そのもの。**girls / series と違って
    # ASCII のキーが無い（人名に機械的なキーを振る意味が薄く、スプレッドシートの
    # 列を増やすことになるため）。
    def singers
      @singers ||= fetch_singers
    end

    # ⚠⚠ **表記の揺れを吸収して引く。**スプレッドシートは「宮本 佳那子」のように
    # 姓名の間に空白を持つが、⚠ **iTunes 由来の曲データの名義は「宮本佳那子」**。
    # 空白の有無で引けなくなると、利用側（`pooza/makoto2` のカバー選曲）が
    # **静かに 1 件も一致しない**形で壊れる。
    #
    # ⚠ **名前で当たらなければ、あだ名（`nicknames`）で引く**（#399・「くどまゆ」→ 工藤 真由）。
    # 🔴 **あだ名が 2 人以上に当たったら引かない。**取り違えて別の人を返すより、無いと言うほうが安全。
    def find_singer(name)
      key = self.class.normalize_name(name)
      return nil if key.empty?
      if (singer = singers.find {|s| self.class.normalize_name(s[:name]) == key})
        return singer
      end
      matches = singers.select do |s|
        s[:nicknames].any? {|nickname| self.class.normalize_name(nickname) == key}
      end
      return matches.one? ? matches.first : nil
    end

    # 作品ごとの主題歌・挿入歌（「プリキュア主題歌一覧」スプレッドシート・#445）。
    def themes
      @themes ||= fetch_themes
    end

    def find_themes(series)
      series = series.to_s
      themes.select {|theme| theme[:series] == series}
    end

    # ⚠ 全角・半角と空白を落とすだけ。**表記の同一性の判定はここが唯一の正本**に
    # なるので、利用側でそれぞれ正規化を書かせない。
    def self.normalize_name(value)
      value.to_s.unicode_normalize(:nfkc).gsub(/[[:space:]]/, '')
    end

    private

    def initialize
      @http = HTTP.new
    end

    def fetch_girls
      url = "#{config['/gas/girls/url']}?action=girls"
      @http.get(url).map {|record| record.transform_keys(&:to_sym)}
    end

    def fetch_series
      url = "#{config['/gas/series/url']}?action=series"
      @http.get(url).map do |record|
        h = record.transform_keys(&:to_sym)
        h[:title] = h.delete(:series) if h.key?(:series)
        h
      end
    end

    def fetch_singers
      @http.get("#{deployed_url('singers')}?action=singers").map do |record|
        h = record.transform_keys(&:to_sym)
        h[:members] = Array(h[:members])
        # ⚠ 古い GAS（列を足す前のデプロイ）は `nicknames` を返さない。空配列にそろえる。
        h[:nicknames] = Array(h[:nicknames])
        h
      end
    end

    def fetch_themes
      url = "#{deployed_url('themes')}?action=themes"
      @http.get(url).map {|record| record.transform_keys(&:to_sym)}
    end

    # ⚠⚠ **未デプロイのまま叩かれたら、HTTP の失敗ではなく設定の誤りとして落とす。**
    # 「404 が返る」より「まだ用意していない」と言えたほうが、原因がすぐ分かる。
    def deployed_url(name)
      url = config["/gas/#{name}/url"].to_s
      return url unless url.empty? || url.include?('REPLACE_ME')
      raise Ginseng::ConfigError, "/gas/#{name}/url is not configured (GAS が未デプロイ)"
    end
  end
end
