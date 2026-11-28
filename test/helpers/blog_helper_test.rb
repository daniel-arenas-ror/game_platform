require "test_helper"

class BlogHelperTest < ActionView::TestCase
  test "renders Markdown, a top heading becomes h2" do
    html = blog_markdown("# Big\n\n## Tips\n\n**bold** and [a link](https://grouparty.com)\n\n- one\n- two")
    assert_includes html, "<h2>Big</h2>"
    assert_includes html, "<h2>Tips</h2>"
    assert_includes html, "<strong>bold</strong>"
    assert_includes html, '<a href="https://grouparty.com">a link</a>'
    assert_includes html, "<li>one</li>"
    assert_not_includes html, "<h1"
  end

  test "drops HTML and script links" do
    html = blog_markdown("<script>alert(1)</script>\n\nHi <img src=x onerror=alert(1)>\n\n[x](javascript:alert(1))")
    assert_not_includes html, "<script"
    assert_not_includes html, "onerror"
    assert_not_includes html, "javascript:"
  end
end
