#!/usr/bin/env ruby
# 作品ごとの主題歌・挿入歌の下書きを、日本語版ウィキペディアの各作品の記事から作る（#445）。
#
#   bin/theme_songs.rb                          # 全作品の下書きを TSV で出す
#   bin/theme_songs.rb --known themes.tsv       # スプレッドシートに無い行だけを出す（2 回目から）
#   bin/theme_songs.rb --cache tmp/wikipedia    # 記事を手元に置き、2 回目から取りに行かない
#
# 🔴 スプレッドシートは書き換えない。出た行はオーナーがレビューしてから足す（もっともらしい間違いが混ざる）。
# ⚠ ウィキペディアは続けて叩くと 429 で止める。1 記事ずつ間隔を空ける（INTERVAL）。
# ⚠ 記事によって節の組み方が違う（小見出しで役割を分ける形と、行頭の `;` で分ける形）。
#    2 作品で 1 本の記事を共有するものは、作品の小見出し（SHARED）で読み分ける。
# ⚠ 曲名と役割は事実の一覧で著作物ではないが、出典として docs/datasource-design.md に書く。
#
# アプリを起こさない（標準ライブラリだけ）。作品の一覧は cure-api の /series から引く。

require 'fileutils'
require 'json'
require 'net/http'
require 'optparse'
require 'uri'

module ThemeSongs
  API = 'https://ja.wikipedia.org/w/api.php'.freeze
  SERIES = 'https://cure-api.precure.ml/series'.freeze
  USER_AGENT = 'cure-api-theme-songs/1.0 (https://github.com/pooza/cure-api)'.freeze
  INTERVAL = 5
  COLUMNS = ['series', 'role', 'period', 'title', 'singer'].freeze

  # 作品の key → 記事名（NFKC にした題名で引けないもの）と、共有する記事の中の作品の小見出し。
  ARTICLES = {
    'unmarked' => {page: 'ふたりはプリキュア', section: '『ふたりはプリキュア』'},
    'max_heart' => {page: 'ふたりはプリキュア', section: '『ふたりはプリキュア Max Heart』'},
    'yes' => {page: 'Yes!プリキュア5', section: 'Yes!プリキュア5'},
    'yes_gogo' => {page: 'Yes!プリキュア5', section: 'Yes!プリキュア5GoGo!'},
    'tropical_rouge' => {page: 'トロピカル〜ジュ!プリキュア'},
    'otona_2023' => {page: "キボウノチカラ〜オトナプリキュア'23〜"},
    # ⚠ 第 2 期（MIRAI DAYS）の曲は第 1 期の記事の同じ節にあり、説明に「第2期」と書かれている。
    'maho_girls' => {page: '魔法つかいプリキュア!', drop: /第2期(?:オープニング|エンディング|挿入歌)/},
    'maho_girls_mirai_days' => {page: '魔法つかいプリキュア!', only: /第2期(?:オープニング|エンディング|挿入歌)/},
  }.freeze

  ROLES = {'オープニング' => 'OP', 'エンディング' => 'ED', '挿入歌' => '挿入歌'}.freeze

  # 曲の見出しの題。⚠ 題そのものが「」を含む曲は `『「笑うが勝ち！」でGO!』` と書かれるので、先に見る。
  TITLES = [/『(「.+?」.*?)』(.*)\z/, /「(.+?)」(.*)\z/].freeze
  # 歌い手のあとに ` / ` で続く、歌い手でない人（振り付け・編曲など）。⚠ 「人 / 姿（声優）」「コーラス」は残す。
  OTHER_CREDITS = %r{\s*/\s*[^/]*(?:振り付け|編曲|作詞|作曲)\s*[-：:].*\z}

  module_function

  def get_json(uri)
    request = Net::HTTP::Get.new(uri)
    request['User-Agent'] = USER_AGENT
    4.times do |attempt|
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true) {|http| http.request(request)}
      return JSON.parse(response.body) if response.is_a?(Net::HTTPSuccess)
      raise "#{uri}: #{response.code}" unless response.code == '429'
      sleep(60 * (attempt + 1))
    end
    raise "#{uri}: 429"
  end

  def wikitext(page, cache)
    path = cache && File.join(cache, "#{page.tr('/', '_')}.txt")
    return File.read(path) if path && File.exist?(path)
    sleep(INTERVAL)
    uri = URI(API)
    uri.query = URI.encode_www_form(action: 'parse', page: page, prop: 'wikitext', format: 'json',
      formatversion: 2, redirects: 1)
    text = get_json(uri).dig('parse', 'wikitext')
    File.write(path, text.to_s) if path && text
    return text
  end

  # 記事の行から飾りを落とす（リンク・テンプレート・注釈・強調）。
  def clean(text)
    text = text.gsub(%r{<ref[^>]*/>}, '').gsub(%r{<ref[^>]*>.*?</ref>}m, '').gsub(/<!--.*?-->/m, '')
    text = text.gsub(/<[^>]+>/, '')
    # ⚠ 中身が名前のテンプレート（`{{Vau|キュア・カルテット|link=1}}` など）は最初の引数を残す。
    loop do
      kept = text.gsub!(/\{\{(?:Vau|nobr)\|([^|{}]*)[^{}]*\}\}/, '\1')
      break unless kept || text.gsub!(/\{\{[^{}]*\}\}/, '')
    end
    text = text.gsub(/\[\[(?:[^\]|]*\|)?([^\]]*)\]\]/, '\1').gsub("'''", '').gsub("''", '')
    return text.strip
  end

  # 主題歌の節（`== 主題歌 ==` から次の `== … ==` まで）。共有の記事は作品の小見出しの中だけ。
  def theme_section(text, section = nil)
    lines = text.lines.map(&:chomp)
    start = lines.index {|line| line.match?(/\A==\s*主題歌\s*==\s*\z/)}
    return [] unless start
    finish = lines[(start + 1)..].index {|line| line.match?(/\A==[^=].*==\s*\z/)}
    lines = lines[(start + 1)...(finish ? start + 1 + finish : lines.size)]
    return lines unless section
    head = lines.index {|line| line.match?(/\A===\s*#{Regexp.escape(section)}\s*===\s*\z/)}
    return [] unless head
    tail = lines[(head + 1)..].index {|line| line.match?(/\A===[^=]/)}
    return lines[(head + 1)...(tail ? head + 1 + tail : lines.size)]
  end

  def role_of(line)
    ROLES.each {|word, role| return role if line.include?(word)}
    return nil
  end

  # 節の行を曲の行にする。
  def parse(key, lines)
    rows = []
    role = nil
    lines.each_with_index do |raw, index|
      break if raw.match?(/\A===\s*音楽CD/)
      line = clean(raw)
      if raw.start_with?('=')
        role = role_of(line) || role
        next
      end
      next unless raw.match?(/\A:?;/)
      role = role_of(line.sub(/「.*/, '')) || role
      # ⚠ 役割がまだ決まらない曲も拾う（説明の文で役割を書く記事がある → `attach_details`）。
      next unless (matched = TITLES.lazy.filter_map {|pattern| line.match(pattern)}.first)
      period = matched[2][/[（(]([^）)]*話[^）)]*)[）)]/, 1].to_s
      row = {'series' => key, 'role' => role, 'period' => period.strip, 'title' => matched[1].strip}
      rows.push(row.merge('singer' => '', 'line' => index))
    rescue => e
      warn "#{key}: #{e.message}"
    end
    return rows
  end

  # 曲の行のあとに続く説明から、歌い手（`歌 - …`・`歌唱 - …`・`歌：…`・`…による`）を拾う。
  # 見出しでも行頭でも役割が決まらなかった曲は、説明の文（「…によるオープニングテーマ」）から決める。
  #
  # ⚠ 説明は `parse` が覚えた行（`line`）から読む。題で探し直すと、同じ題の曲が 2 回
  # 出てくる節（話数で歌い手が違う版など）で、どの版にも最初の版の歌い手が付く。
  def attach_details(rows, lines)
    texts = lines.map {|line| clean(line)}
    rows.each do |row|
      index = row.delete('line')
      detail = texts[(index + 1)..].take_while {|text| !next_song?(text)}
      row['detail'] = [texts[index], *detail].join("\n")
      complete(row, detail)
    end
    return rows.select {|row| row['role']}
  end

  def complete(row, detail)
    row['singer'] = detail.lazy.filter_map {|text| singer_in(text)}.first.to_s
    row['role'] ||= role_of(detail.join)
    row['period'] = detail.join[/(第\d+話)挿入歌/, 1].to_s if row['period'].empty?
    return row
  end

  # 1 本の記事の同じ節に 2 作品の曲があるとき、説明の語で振り分ける（`only` / `drop`）。
  def pick(rows, article)
    rows = rows.select {|row| row['detail'].to_s.match?(article[:only])} if article[:only]
    rows = rows.reject {|row| row['detail'].to_s.match?(article[:drop])} if article[:drop]
    return rows
  end

  def next_song?(text)
    return true if text.match?(/\A:?;/)
    return text.include?('「') && !text.start_with?(':')
  end

  def singer_in(text)
    matched = text.match(/歌唱?\s*[-：:]\s*(.+?)(?:、コーラス.*)?\z/)
    return matched[1].sub(OTHER_CREDITS, '').strip if matched
    matched = text.match(/\A:\s*(.+?)による/)
    return matched[1].strip if matched && singer?(matched[1])
    return nil
  end

  # 「…による」の前が歌い手らしいか（説明の文を拾わない）。
  def singer?(text)
    return false if text.length > 120
    return !text.match?(/『|映像|第\d+話|では|手がけ/)
  end

  def draft(cache)
    series = get_json(URI(SERIES))
    missing = []
    rows = series.flat_map do |entry|
      key = entry['key']
      article = ARTICLES.fetch(key, {page: entry['title'].unicode_normalize(:nfkc)})
      text = wikitext(article[:page], cache)
      lines = text ? theme_section(text, article[:section]) : []
      found = pick(attach_details(parse(key, lines), lines), article)
      missing.push(key) if found.empty?
      found
    end
    return rows, missing
  end

  def read_known(path)
    lines = File.readlines(path, chomp: true)
    header = lines.shift.split("\t")
    return lines.map {|line| header.zip(line.split("\t", -1)).to_h}
  end

  def options(argv)
    options = {}
    OptionParser.new do |parser|
      parser.on('--cache DIR', '記事を置く場所') {|dir| options[:cache] = dir}
      parser.on('--known FILE', 'スプレッドシートの TSV（これに無い行だけを出す）') {|file| options[:known] = file}
    end.parse!(argv)
    return options
  end

  # ⚠ インストの印はレビューで足すことがある（記事の見出しには無い）ので、比べるときは外す。
  def plain_title(row)
    return row['title'].to_s.delete_suffix('（インストゥルメンタル）')
  end

  # スプレッドシートに無い行だけを残し、「新しい曲」か「役割が違う」かを添える。
  def unknown(rows, path)
    known = read_known(path)
    keys = known.to_set {|row| [row['series'], row['role'], plain_title(row)]}
    titles = known.to_set {|row| [row['series'], plain_title(row)]}
    rows = rows.reject {|row| keys.include?([row['series'], row['role'], plain_title(row)])}
    rows.each do |row|
      row['note'] = titles.include?([row['series'], plain_title(row)]) ? '役割が違う' : '新しい曲'
    end
    return rows
  end

  def main(argv)
    options = options(argv)
    FileUtils.mkdir_p(options[:cache]) if options[:cache]
    rows, missing = draft(options[:cache])
    rows = unknown(rows, options[:known]) if options[:known]
    columns = options[:known] ? [*COLUMNS, 'note'] : COLUMNS
    puts columns.join("\t")
    rows.each {|row| puts row.values_at(*columns).map {|value| value.to_s.tr("\t", ' ')}.join("\t")}
    warn "⚠ 読めなかった作品（記事が無いか、節の形が違う）: #{missing.join(', ')}" if missing.any?
    warn "#{rows.size} 行"
  end
end

ThemeSongs.main(ARGV) if $PROGRAM_NAME == __FILE__
