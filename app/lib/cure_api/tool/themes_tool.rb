module CureAPI
  # 作品ごとの主題歌・挿入歌（「プリキュア主題歌一覧」スプレッドシート・#445）。
  #
  # 1 行 1 曲・1 役割。`role` は `OP` / `ED` / `挿入歌`。⚠ **同じ曲が別の役割や別の作品で
  # 何度も出る**（TV の ED が挿入歌にも使われた、など）ので、曲名は識別子にならない。
  #
  # 利用側の例: `pooza/makoto2` のチャットボットが、曲の役割を根拠に感想を言う（makoto2#757）。
  class ThemesTool < Tool
    def exec(args = {})
      return all unless args[1]
      return themes(args[1])
    end

    def all
      return datasource.themes
    end

    # ⚠ **作品はあるが曲がまだ無い（放送前の新作）なら空配列。**404 は作品そのものが無いとき。
    def themes(name)
      raise Ginseng::NotFoundError, "series '#{name}' not found" unless datasource.find_series(name)
      return datasource.find_themes(name)
    end

    def endpoints
      return [
        {path: '/themes', description: 'すべての主題歌・挿入歌 (JSON)'},
        {
          path: '/themes/:series', description: '指定したシリーズの主題歌・挿入歌 (JSON)',
          href: '/themes/dokidoki', index: '/series/index',
          cli_examples: [
            '  ex) bin/cure.rb themes dokidoki # ドキドキ！プリキュアの曲を表示',
          ],
        },
      ]
    end
  end
end
