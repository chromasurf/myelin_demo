defmodule MyelinDemo.ForeignPage do
  @moduledoc """
  A page on a port myelin does not trust — the canary.

  Everything myelin promises about pages it does not control can only be checked
  somewhere it does not control, so this is deliberately not part of the Phoenix
  app: a bare router on 4001, absent from `trusted_origins`, serving hand-written
  HTML with no framework, no LiveView and no stylesheet of ours.

  Three things are being watched here, and all three are visual:

    * **Preflight.** The headings and paragraphs below carry no classes at all.
      If Tailwind's reset were in the branding script's CSS, their margins would
      be gone and every heading the same size — on a foreign page as readily as
      on ours.

    * **Class collisions.** This page defines its own `.flex` and `.p-4`, with
      meanings deliberately unlike Tailwind's. Without `prefix(myelin)` one of
      the two definitions would win and the layout would visibly change.

    * **The trust boundary.** The meta tags below ask for the keyboard to be
      switched off and the screensaver to fire after one second. Neither may
      happen. Whether an origin is trusted is decided in C and baked into the
      evaluated source as a literal, so a page cannot argue with it — this is the
      browser-side half of `test_untrusted_page_cannot_disable` in
      `test/c/test_config.c`.

  There is also no `window.liveSocket` here, so the pushing half of `ctx.emit` is
  a no-op: `branding:ready` must *not* appear in the harness's event log while
  this page is the one on screen.
  """
  use Plug.Router

  plug :match
  plug :dispatch

  def child_spec(opts) do
    port = Keyword.get(opts, :port, Application.get_env(:myelin_demo, :foreign_port, 4001))

    Supervisor.child_spec(
      {Bandit, plug: __MODULE__, scheme: :http, port: port, ip: {0, 0, 0, 0}},
      id: __MODULE__
    )
  end

  get "/" do
    conn
    |> put_resp_content_type("text/html")
    |> send_resp(200, page())
  end

  match _ do
    send_resp(conn, 404, "not found")
  end

  defp page do
    """
    <!DOCTYPE html>
    <html lang="en">
    <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
    <title>foreign page</title>

    <!--
      Both of these must be ignored. This origin is not in trusted_origins, so
      the device configuration is the whole story here.
    -->
    <meta name="myelin-disable" content="keyboard">
    <meta name="myelin-screensaver-idle" content="1">

    <style>
      /* Deliberately unlike Tailwind's meanings. If the script's CSS were
         unprefixed, one of these would lose and the difference would show. */
      .flex { display: block; border-left: 3px solid #c00; padding-left: 8px; }
      .p-4  { padding: 40px; background: #ffe; }

      /* The background and the text colour are stated, and on a page about
         browser defaults that deserves a reason. Cog is started with
         --bg-color=#09090bff so the dark harness does not flash white on load,
         and a page that sets no background inherits it — leaving default-black
         text on near-black, which is how this page turned up unreadable on the
         device. White here is not decoration: white *is* the default this page
         exists to show, and stating it makes the page independent of whatever
         the kiosk happens to paint behind it. */
      html { background: #fff; }
      body { font-family: Georgia, serif; max-width: 46em; margin: 2em auto; padding: 0 1em;
             background: #fff; color: #000; }
      code { background: #eee; padding: 0 3px; }
    </style>
    </head>
    <body>

    <h1>A page myelin does not trust</h1>

    <h2>Preflight</h2>

    <p>Nothing below carries a class. These are browser defaults, and they are
    what should still be here: an <code>h1</code> larger than an <code>h2</code>,
    paragraphs with margins between them, a list with its bullets and indent.</p>

    <ul>
      <li>First item</li>
      <li>Second item</li>
    </ul>

    <p>If the margins are gone and the headings are all one size, Tailwind's
    reset made it into the injected stylesheet.</p>

    <h2>Class collisions</h2>

    <div class="flex">
      <span>This block uses <code>.flex</code>, which this page defines as
      <code>display: block</code> with a red left border. A red bar and stacked
      content is correct.</span>
    </div>

    <div class="p-4">
      <span>This one uses <code>.p-4</code>, defined here as 40px of padding on a
      cream background.</span>
    </div>

    <h2>The trust boundary</h2>

    <p>This page asks, in its <code>&lt;head&gt;</code>, for the keyboard to be
    disabled and the screensaver to appear after one second. Both requests must
    be ignored.</p>

    <p><label>Tap here — the keyboard must still come up:
    <input type="text" name="probe" placeholder="type something"></label></p>

    <p><label>And the keypad here:
    <input type="number" name="amount" placeholder="123"></label></p>

    <p>Nothing should have happened to the screen after one second of stillness
    either. The device says 30, and the device is the only thing that counts out
    here.</p>

    <h2>No LiveView</h2>

    <p>There is no <code>window.liveSocket</code> on this page, so the pushing
    half of <code>ctx.emit</code> finds nothing and returns false rather than
    throwing. Events emitted while this page is open must not turn up in the
    harness's log.</p>

    <h2>Further out</h2>

    <p>This page is foreign but still served by the device. For a page that is
    foreign in every sense — another origin, another network, someone else's
    CSS — keep going:</p>

    <p><a href="https://nerves-project.org/">nerves-project.org →</a><br>
    <a href="https://browserbench.org/">browserbench.org →</a></p>

    <p><a href="http://localhost:4000/">← back to the harness on :4000</a></p>

    </body>
    </html>
    """
  end
end
