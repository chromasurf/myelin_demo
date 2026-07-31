defmodule MyelinDemo.BrandingBuildTest do
  @moduledoc """
  The asset pipeline, pinned.

  Every assertion here is a claim myelin's README makes about building a script
  with esbuild and Tailwind. They were all true when this project was written and
  none of them had ever been checked, so they are checked here — against the
  actual build output, not against the configuration that produced it.

  Needs `mix assets.build` to have run.
  """
  use ExUnit.Case, async: true

  @build "priv/myelin/branding/build"
  @js Path.join(@build, "branding.js")
  @css Path.join(@build, "branding.css")

  setup_all do
    unless File.exists?(@js) and File.exists?(@css) do
      flunk("run `mix assets.build` first — #{@build} is empty")
    end

    %{js: File.read!(@js), css: File.read!(@css)}
  end

  describe "the manifest" do
    test "names the build directory, and does not leave the script's own directory" do
      manifest = :json.decode(File.read!("priv/myelin/branding/manifest.json"))

      assert [%{"js" => js, "css" => css} = script] = manifest["content_scripts"]
      assert js == ["build/branding.js"]
      assert css == ["build/branding.css"]
      assert script["run_at"] == "document_end"

      for path <- js ++ css do
        refute String.starts_with?(path, "/")
        refute String.contains?(path, "..")
      end
    end

    test "every file it names exists" do
      manifest = :json.decode(File.read!("priv/myelin/branding/manifest.json"))
      [script] = manifest["content_scripts"]

      for path <- script["js"] ++ script["css"] do
        full = Path.join("priv/myelin/branding", path)
        assert File.exists?(full), "the manifest names #{path} but it was not built"
      end
    end
  end

  describe "the JavaScript bundle" do
    test "is a bare IIFE — no top-level import or export", %{js: js} do
      assert String.starts_with?(String.trim_leading(js), "(()")

      refute js =~ ~r/^\s*import\s/m
      refute js =~ ~r/^\s*export\s/m
    end

    test "writes nothing to window", %{js: js} do
      # --global-name would produce `var X = (() => {…})()` at the top level and
      # leak the script's settings to every page it runs on. The only window
      # access left should be the ones the script makes deliberately.
      refute js =~ ~r/^var \w+ = \(\(\) =>/

      for line <- String.split(js, "\n"), line =~ "window." do
        assert line =~ "window.setInterval",
               "unexpected window access in the bundle: #{String.trim(line)}"
      end
    end

    test "leaves ctx as a free reference", %{js: js} do
      # ctx is the wrapper's parameter, not a global. If esbuild had renamed it or
      # treated it as an import, the script would throw the moment it ran.
      assert js =~ "ctx.config("
      assert js =~ "ctx.emit("
      assert js =~ "ctx.on("

      refute js =~ ~r/(var|let|const)\s+ctx\b/
    end

    test "actually bundled all three source files", %{js: js} do
      # createBadge comes from badge.ts, formatTime from clock.js. Their presence
      # is the difference between a bundle and a transpiled entry point.
      assert js =~ "function createBadge"
      assert js =~ "function formatTime"
    end

    test "parses when wrapped the way the injector wraps it", %{js: js} do
      # c_src/injector.c:266 — the prologue shares line 1 with the file's first
      # line so stack-trace line numbers stay correct.
      wrapped = ~s[(function (ctx) {"use strict";#{js}\n})]

      path = Path.join(System.tmp_dir!(), "myelin_branding_wrapped.js")
      File.write!(path, wrapped)
      on_exit(fn -> File.rm(path) end)

      {output, status} = System.cmd("node", ["--check", path], stderr_to_stdout: true)
      assert status == 0, "wrapped bundle does not parse: #{output}"
    end

    test "is not minified, so a stack trace still points somewhere", %{js: js} do
      # myelin's README asks for this explicitly: in a minified bundle everything
      # is on line 1, where the wrapper's prologue shifts the columns.
      assert length(String.split(js, "\n")) > 20
    end
  end

  describe "the stylesheet" do
    test "carries no preflight", %{css: css} do
      # The reset would land on a foreign page as readily as on ours.
      refute css =~ "box-sizing"
      refute css =~ ~r/margin:\s*0\s*;/
      refute css =~ "-moz-tab-size"
      refute css =~ ~r/^\s*(h1|h2|h3|p|img|ul|ol|blockquote)\s*[,{]/m
    end

    test "prefixes every utility", %{css: css} do
      selectors = Regex.scan(~r/^\s*\.([a-zA-Z][\w\\:.\/\[\]-]*)/m, css, capture: :all_but_first)

      assert selectors != []

      for [selector] <- selectors do
        assert String.starts_with?(selector, "myelin"),
               ".#{selector} is unprefixed and would collide with the visited page"
      end
    end

    test "the prefix separator is a colon, not a hyphen", %{css: css} do
      # Tailwind v4 spells a prefix `myelin:flex`; v3 spelled it `myelin-flex`.
      # Worth pinning because myelin's README draws an analogy to the hand-written
      # class names (myelin-osk, myelin-screensaver), which are v3's shape.
      assert css =~ ~S(.myelin\:flex)
    end

    test "contains no class from the page's own stylesheet", %{css: css} do
      # `source(none)` on the utilities import. Without it, v4 scans the whole
      # project and the page's classes end up injected into every foreign page.
      for class <- ~w(zinc emerald sky-4 antialiased grid-cols max-w-) do
        refute css =~ class, "#{class} leaked in from the page — is source(none) still there?"
      end
    end

    test "stays small enough to inject on every page load", %{css: css} do
      # README: "a few KB" without preflight and with a tight glob.
      assert byte_size(css) < 20_000
    end
  end
end
