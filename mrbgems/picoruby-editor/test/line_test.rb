module Editor
  class Line
    class Input
      attr_accessor :chunks

      def read_nonblock(_size)
        chunk = @chunks.shift || raise("unexpected read")
        raise Interrupt if chunk == "\x03" # Ctrl-C
        chunk
      end
    end

    # Shadow STDIN only inside Editor::Line so the test can control read boundaries.
    STDIN = Input.new
  end
end

class LineTest < Picotest::Test
  def edit(*chunks)
    stub(Editor).get_screen_size { [24, 80] }
    editor = Editor::Line.new
    stub(editor).refresh {}
    stub(editor).puts {} # Suppress the Ctrl-C message and terminal escape codes.
    Editor::Line::STDIN.chunks = chunks << "\r"
    editor.start do |_editor, buffer, _key|
      return [buffer.current_line, buffer.cursor_x]
    end
  end

  def test_left_arrow_across_reads
    assert_equal ["ab", 1], edit("ab\e", "[D")
  end

  def test_unsupported_csi_keeps_surrounding_text
    assert_equal ["abc", 3], edit("a\e[1~\e[4~b\e[5~\e[6~\e[3Xc")
  end

  def test_modified_delete_across_reads_is_ignored
    assert_equal ["ab", 1], edit("ab\e[D\e[3", ";", "5", "~")
  end

  def test_right_arrow_after_long_csi
    assert_equal ["abc", 2], edit("abc\x01\e[", "1" * 255, "C\e[C\e[C")
  end

  def test_csi_with_private_parameters_and_intermediate_bytes
    assert_equal ["ab", 2], edit("a\e[?25h\e[1", " ", "qb")
  end

  def test_new_escape_interrupts_incomplete_csi
    assert_equal ["ab", 1], edit("ab\e[3\e[D")
  end

  def test_enter_interrupts_incomplete_csi
    assert_equal ["ab", 2], edit("ab\e[3")
  end

  def test_non_csi_escape_keeps_text
    assert_equal ["ab", 2], edit("a\e", "b")
  end

  def test_ctrl_c_discards_pending_escape
    assert_equal ["~", 1], edit("abc\e[3", "\x03", "~")
  end

  def test_delete_at_cursor
    assert_equal ["ac", 1], edit("abc\e[D\e[D\e[3~")
  end

  def test_delete_at_end_of_line
    assert_equal ["abc", 3], edit("abc\e[3~")
  end

  def test_delete_across_reads
    assert_equal ["aXc", 2], edit("aあc\e[D\e[D\e", "[", "3", "~X")
  end

  def test_backspace_before_cursor
    assert_equal ["bc", 0], edit("abc\e[D\e[D\x7f")
  end
end
