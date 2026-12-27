module CureAPI
  class SeriesTool < Tool
    def exec(args = {})
      case args[1]&.underscore
      when nil
        return all
      when 'index'
        return index
      else
        return series(args[1])
      end
    end

    def index
      return datasource.series.map {|s| s[:key]}
    end

    def all
      return datasource.series
    end

    def series(name)
      s = datasource.find_series(name)
      raise Ginseng::NotFoundError, "series '#{name}' not found" unless s
      return s
    end

    def endpoints
      return [
        {path: '/series', description: 'すべてのシリーズ (JSON)'},
        {path: '/series/index', description: 'すべてのシリーズの名前 (JSON)'},
        {
          path: '/series/:name', description: '指定したシリーズ (JSON)',
          href: '/series/dokidoki', index: '/series/index',
          cli_examples: [
            '  ex) bin/cure.rb series unmarked # ふたりはプリキュアを表示',
          ],
        },
      ]
    end
  end
end
