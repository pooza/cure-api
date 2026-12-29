module CureAPI
  class Tool
    include Package

    attr_reader :type

    def exec(args = {})
      raise Ginseng::ImplementError, "'#{__method__}' not implemented"
    end

    def body(args = {})
      result = exec(args)
      contents = ["Content-Type: #{type}", '']
      if result.is_a?(String)
        contents.push(result)
      else
        contents.push(JSON.pretty_generate(result))
      end
      return contents.join("\n")
    end

    # CLI のヘルプと GET / の一覧で、パスと説明を共有する。
    def endpoints
      return []
    end

    def help
      entries = endpoints
      return ["-- #{self.class} のヘルプは未定義 --"] if entries.empty?
      return entries.flat_map do |entry|
        command = entry[:path].delete_prefix('/').tr('/', ' ')
        ["bin/cure.rb #{command} - #{entry[:description]}", *entry[:cli_examples]]
      end
    end

    def self.create(name)
      return "CureAPI::#{name.camelize}Tool".constantize.new
    end

    def self.all
      return enum_for(__method__) unless block_given?
      config['/tools'].each do |name|
        yield create(name)
      end
    end

    private

    def initialize
      @type = 'application/json; charset=UTF-8'
    end

    def datasource
      return Datasource.instance
    end
  end
end
