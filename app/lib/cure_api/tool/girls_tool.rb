module CureAPI
  class GirlsTool < Tool
    def exec(args = {})
      case args[1]&.underscore
      when nil
        return all
      when 'index'
        return index
      when 'calendar'
        @type = 'text/calendar; charset=UTF-8'
        return ical
      else
        return girl(args[1])
      end
    end

    def all
      return datasource.girls.map(&:to_h)
    end

    def index
      return datasource.girls.map(&:key)
    end

    def ical
      ical = Icalendar::Calendar.new
      ical.append_custom_property('X-WR-CALNAME;VALUE=TEXT', 'プリキュアの誕生日')
      GirlsBirthdayCalendar.new(years: 2).events.each do |date, girls|
        girls.each do |girl|
          ical.event do |e|
            e.summary = "#{girl.human_name}（#{girl.precure_name}）の誕生日"
            e.dtstart = Icalendar::Values::Date.new(date)
          end
        end
      end
      ical.publish
      return ical.to_ical
    end

    def girl(name)
      girl = datasource.find_girl(name)
      raise Ginseng::NotFoundError, "girl '#{name}' not found" unless girl
      return girl.to_h
    end

    def endpoints
      return [
        {path: '/girls', description: 'すべてのプリキュア (JSON)'},
        {path: '/girls/index', description: 'すべてのプリキュアの名前 (JSON)'},
        {
          path: '/girls/:name', description: '指定したプリキュア (JSON)',
          href: '/girls/cure_black', index: '/girls/index',
          cli_examples: [
            '  ex) bin/cure.rb girls black # キュアブラックを表示',
          ],
        },
        {path: '/girls/calendar', description: 'プリキュアの誕生日カレンダー (iCalendar)'},
      ]
    end
  end
end
