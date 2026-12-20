require File.join(CureAPI::Environment.dir, 'bin/theme_songs.rb')

require 'tempfile'

module CureAPI
  # 主題歌の下書きの道具（#445）の、記事の読み取り。⚠ 記事は取りに行かず、実際の記事にあった形の行を渡す。
  class ThemeSongsTest < TestCase
    def rows(*lines)
      lines = ['=== エンディングテーマ ===', *lines]
      return ::ThemeSongs.attach_details(::ThemeSongs.parse('key', lines), lines)
    end

    def test_singer
      assert_equal('吉田仁美', rows(';「ラブリンク」', ': 作詞 - 利根川貴之 / 歌 - [[吉田仁美]]').first['singer'])
    end

    # ⚠ Go!プリンセスプリキュアの記事は「歌唱 - 」と書く。
    def test_singer_written_as_vocal
      row = rows('; 「[[夢は未来への道]]」（第26話 - 第50話）', ': 作曲・編曲 - 石塚玲依 / 歌唱 - 北川理恵').first

      assert_equal('北川理恵', row['singer'])
      assert_equal('第26話 - 第50話', row['period'])
    end

    # ⚠ 歌い手のあとに続く振り付け・編曲は、歌い手ではない。
    def test_singer_without_other_credits
      assert_equal('キュアスター（CV：成瀬瑛美）', ::ThemeSongs.singer_in(': 歌 - キュアスター（CV：成瀬瑛美） / 振り付け：石川由佳（emoTION）'))
      assert_equal('宮本佳那子・吉武千颯', ::ThemeSongs.singer_in(': 歌 - 宮本佳那子・吉武千颯 / リレー編曲 - 馬瀬みさき'))
    end

    # 🔴 **姿の名前とコーラスは落とさない**（同じ ` / ` で続く）。
    def test_singer_keeps_forms_and_chorus
      ['花咲つぼみ / キュアブロッサム（水樹奈々）', 'Machico / コーラス - トロピカる部'].each do |singer|
        assert_equal(singer, ::ThemeSongs.singer_in(": 歌 - #{singer}"))
      end
    end

    # ⚠ 題そのものが「」を含む曲は、外側が『』になる。
    def test_title_with_brackets
      assert_equal('「笑うが勝ち！」でGO!', rows(';『「笑うが勝ち！」でGO!』', ': 歌 - 五條真由美').first['title'])
      assert_equal('ラブリンク', rows(';「ラブリンク」（第27話 - 第49話）').first['title'])
    end

    # 🔴 インストの印の有無だけが違う曲を、新しい曲として出さない（どちらの側に付いていても）。
    def test_unknown_ignores_the_instrumental_mark
      Tempfile.create('known') do |file|
        file.write("series\trole\ttitle\nkey\t挿入歌\tA（インストゥルメンタル）\nkey\t挿入歌\tB\n")
        file.flush
        rows = [['挿入歌', 'A'], ['挿入歌', 'B（インストゥルメンタル）'], ['ED', 'A'], ['挿入歌', 'C']]
          .map {|role, title| {'series' => 'key', 'role' => role, 'title' => title}}

        assert_equal([['A', '役割が違う'], ['C', '新しい曲']],
          ::ThemeSongs.unknown(rows, file.path).map {|row| row.values_at('title', 'note')})
      end
    end
  end
end
