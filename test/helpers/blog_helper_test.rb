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

  def para(words) = ("word " * words).strip + "\n\n"

  test "a short post has no ad inside its text" do
    assert_equal 1, blog_body_parts(para(100) + "## Middle\n\n" + para(100)).size
  end

  test "a long post is cut once, before the heading nearest the middle" do
    text = para(200) + "## Early\n\n" + para(100) + "## Middle\n\n" + para(300) + "## Late\n\n" + para(50)
    first, second = blog_body_parts(text)
    assert_includes first, "<h2>Early</h2>"
    assert second.start_with?("<h2>Middle</h2>")
    assert_not_includes first, "Middle"
  end

  test "without a heading in the middle, it's cut between paragraphs" do
    parts = blog_body_parts(para(150) * 6)
    assert_equal 2, parts.size
    assert parts.last.start_with?("<p>")
  end

  test "[ad] lines pick the spots, up to two, and never show" do
    parts = blog_body_parts(para(20) + "[ad]\n\n" + para(20) + "[ad]\n\n" + para(20) + "[ad]\n\n" + para(20))
    assert_equal 3, parts.size
    assert(parts.none? { _1.include?("[ad]") })
  end
end
