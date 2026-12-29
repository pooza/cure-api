module CureAPI
  class HelpTool < Tool
    def exec(args = {})
      return Tool.all.map(&:help).flatten.join("\n")
    end

    def endpoints
      return [
        {path: '/help', description: 'ヘルプ'},
      ]
    end

    private

    def initialize
      super
      @type = 'text/plain; charset=UTF-8'
    end
  end
end
