defmodule MyelinDemo.ScriptOptions do
  @moduledoc """
  What each script can be told, hard-coded from what the scripts read today.

  `kind` picks the control: `:enum` is a radio group, `:flag` a checkbox,
  `:number` and `:text` are fields. The *type* of `default` picks what is
  written back — an integer
  default is written as an integer, a list default is split into words and
  written as a list, because that is how `ctx.config` reads it.
  """

  @options %{
    "keyboard" => [
      %{key: "layout", label: "layout", kind: :enum, default: "en", values: ~w(en de)},
      %{key: "numbers", label: "digit row", kind: :flag, default: false},
      %{
        key: "start",
        label: "opens on",
        kind: :enum,
        default: "",
        values: [{"letters", ""}, {"symbols", "symbols"}]
      },
      %{
        key: "keypad",
        label: "keypad for",
        kind: :text,
        default: ~s(input[type="number"], input[inputmode="numeric"], input[inputmode="decimal"])
      },
      %{key: "theme", label: "theme", kind: :enum, default: "auto", values: ~w(auto light dark)},
      %{key: "skip", label: "skip", kind: :text, default: [], note: "regexes vs the hostname"}
    ],
    "screensaver" => [
      # This page asks for 30 in a meta tag and is a trusted origin, so a change
      # here takes effect everywhere except on the page making it.
      %{
        key: "idle",
        label: "idle",
        kind: :number,
        default: 120,
        unit: "s",
        quick: [2, 30, 300],
        note: "this page's own meta tag wins here"
      },
      %{key: "mode", label: "mode", kind: :enum, default: "both", values: ~w(both logo clock)},
      # The script takes any image URL in `image`; the two named answers are the
      # ones this firmware can vouch for. "myelin" resolves against this app's
      # own static images, so it works on localhost:4000 and falls back to the
      # Nerves logo anywhere else.
      %{
        key: "image",
        label: "logo",
        kind: :enum_or_text,
        default: "",
        values: [{"nerves", ""}, {"myelin", "/images/bounce.png"}],
        custom: "custom",
        note: "custom takes any URL this page can reach"
      },
      %{key: "speed", label: "speed", kind: :number, default: 70, unit: "px/s", quick: [40, 140]},
      # A field, not a radio group: the script takes any CSS colour. The two
      # words stay beside it as shortcuts.
      %{key: "color", label: "colour", kind: :text, default: "cycle", quick: ~w(cycle nerves)},
      %{key: "bg", label: "background", kind: :text, default: "#000"}
    ],
    "navbar" => [
      %{key: "height", label: "height", kind: :number, default: 56, unit: "px", quick: [48, 72]},
      %{
        key: "items",
        label: "items",
        kind: :text,
        default: ["home", "reload", "url", "go"],
        note: "order matters"
      },
      %{key: "home", label: "home", kind: :text, default: "/"},
      %{key: "accent", label: "accent", kind: :text, default: ""},
      %{key: "autohide", label: "autohide", kind: :flag, default: false},
      %{key: "theme", label: "theme", kind: :enum, default: "auto", values: ~w(auto light dark)},
      %{
        key: "font",
        label: "font",
        kind: :enum,
        default: "",
        values: [{"bundled", ""}, {"system", "system"}]
      }
    ],
    "statusbar" => [
      %{key: "height", label: "height", kind: :number, default: 28, unit: "px", quick: [24, 40]},
      %{
        key: "items",
        label: "items",
        kind: :text,
        default: ["clock", "url", "online"],
        note: "order matters"
      },
      %{key: "format", label: "clock", kind: :enum, default: "24h", values: ~w(24h 12h)},
      %{key: "text", label: "label", kind: :text, default: "", note: "fixed, shown first"},
      %{key: "bg", label: "background", kind: :text, default: "#1c1f21"},
      %{key: "fg", label: "foreground", kind: :text, default: "#e8ecee"}
    ],
    "domain-block" => [
      %{
        key: "allowlist",
        label: "allowlist",
        kind: :text,
        default: [],
        note: "host[:port], or *.example.com"
      },
      %{key: "home", label: "home", kind: :text, default: "", note: "where the way back leads"},
      %{
        key: "message",
        label: "message",
        kind: :text,
        default: "This page is not part of the terminal."
      }
    ],
    "offline-banner" => [
      %{key: "text", label: "text", kind: :text, default: "No connection"},
      # A probe is the only real answer on this device: the page lives on
      # localhost, so navigator.onLine has nothing to say about the network.
      %{
        key: "probe",
        label: "probe",
        kind: :text,
        default: "",
        quick: ["https://nerves-project.org"],
        note: "a URL to HEAD"
      },
      %{key: "every", label: "every", kind: :number, default: 15, unit: "s", quick: [5, 60]}
    ],
    "touch-feel" => [
      %{key: "rubber", label: "rubber band", kind: :flag, default: true},
      %{key: "inner", label: "rubber in containers", kind: :flag, default: true},
      %{key: "refresh", label: "pull to refresh", kind: :flag, default: true},
      %{key: "back", label: "swipe back", kind: :flag, default: true},
      %{key: "forward", label: "swipe forward", kind: :flag, default: true},
      %{key: "peek", label: "page follows the swipe", kind: :flag, default: true},
      %{key: "top", label: "tap top to scroll up", kind: :flag, default: true},
      %{key: "indicator", label: "scroll indicator", kind: :flag, default: true}
    ],
    "kiosk-guard" => [
      %{
        key: "allow",
        label: "allow",
        kind: :text,
        default: [],
        note: "selection contextmenu cursor zoom drag"
      }
    ],
    "debug-overlay" => [
      %{key: "open", label: "open", kind: :flag, default: false, note: "or three taps top-right"}
    ],
    "branding" => [
      %{key: "label", label: "label", kind: :text, default: "myelin"},
      %{
        key: "corner",
        label: "corner",
        kind: :enum,
        default: "bottom-right",
        values: ~w(bottom-right bottom-left top-right top-left)
      },
      %{key: "clock", label: "clock", kind: :flag, default: true}
    ],

    ## The five from myelin's ideas/, on the path only once one is in /data/myelin.

    "display-lock" => [
      %{key: "pin", label: "pin", kind: :text, default: "0000"},
      %{
        key: "after",
        label: "after",
        kind: :number,
        default: 0,
        unit: "s idle",
        quick: [0, 10],
        note: "0 means on request only"
      },
      %{key: "on-load", label: "on load", kind: :flag, default: false},
      %{key: "message", label: "message", kind: :text, default: "Locked"},
      %{key: "attempts", label: "attempts", kind: :number, default: 3},
      %{key: "timeout", label: "pause", kind: :number, default: 30, unit: "s"}
    ],
    "idle-reload" => [
      %{
        key: "after",
        label: "after",
        kind: :number,
        default: 300,
        unit: "s",
        quick: [5, 300, 99_999]
      },
      %{key: "url", label: "url", kind: :text, default: "/"}
    ],
    "konami" => [
      %{key: "taps", label: "taps", kind: :number, default: 5, quick: [3, 5]},
      %{key: "corner", label: "corner", kind: :number, default: 80, unit: "px"},
      %{key: "within", label: "within", kind: :number, default: 2, unit: "s"}
    ],
    "probe-field" => [
      %{key: "top", label: "top", kind: :text, default: "180px"},
      %{key: "right", label: "right", kind: :text, default: "40px"},
      %{
        key: "left",
        label: "left",
        kind: :text,
        default: "",
        note: "set this and right is ignored"
      }
    ],
    "statusbar-liveview" => [
      %{key: "url", label: "url", kind: :text, default: "http://localhost:4000/statusbar"},
      %{key: "assets", label: "assets", kind: :text, default: "", note: "LiveView client bundle"},
      %{key: "height", label: "height", kind: :number, default: 28, unit: "px", quick: [24, 40]}
    ]
  }

  # What a script lets itself be told — every name it passes to `ctx.on`. Not
  # what it announces: those arrive in the log by themselves and need no button.
  #
  # statusbar:ready is deliberately absent. offline-banner listens for it, but
  # statusbar is what sends it, and a button here would be playing a script
  # rather than driving one.
  @listens %{
    "navbar" => ["navbar:toggle"],
    "screensaver" => ["screensaver:show", "screensaver:hide"],
    "statusbar" => ["screensaver:show", "screensaver:hide"],
    "branding" => ["branding:refresh"],
    "display-lock" => ["display-lock:lock", "display-lock:unlock"]
  }

  @doc "Every option of one script, in the order to show them."
  def for_script(id), do: Map.get(@options, id, [])

  @doc "The events one script listens for, so the page can offer a button per name."
  def listens(id), do: Map.get(@listens, id, [])

  @doc "Whether this build knows the script at all — false for one dropped into /data/myelin."
  def known?(id), do: Map.has_key?(@options, id)

  @doc """
  One option of one script, or nil.

  The only way a key may be written, so the settings form cannot be used to set
  `enabled` or anything else from a crafted payload.
  """
  def fetch(id, key), do: Enum.find(for_script(id), &(&1.key == key))

  @doc """
  An enum's answers as `{label, value}`, the way `radio_group/1` takes them.

  Only `:enum` has any: a `:flag` is a checkbox, and off and on are what a
  checkbox already is.
  """
  def choices(%{values: values}), do: Enum.map(values, &choice/1)

  defp choice({label, value}), do: {label, value}
  defp choice(value), do: {to_string(value), value}

  @doc "What the control compares against: the configured value, or the default."
  def current(option, nil), do: option.default
  def current(_option, set), do: set

  @doc """
  Whether the current value is one nobody picked from the list.

  The custom row of an `:enum_or_text` control is checked exactly then — its
  state is derived from the value, never stored beside it.
  """
  def custom?(option, current) do
    current not in Enum.map(choices(option), &elem(&1, 1))
  end

  @doc """
  Read what the browser sent as the value the script expects.

  `{:ok, value}` to write it, `:default` to drop the key, `:error` to leave
  things alone. Choosing the script's own default drops the key rather than
  writing it, so the configuration carries only what was actually chosen.
  """
  def cast(%{default: default}, raw) when is_boolean(default) do
    case String.trim(raw) do
      "" -> :default
      value -> settled(value in ~w(true 1 on), default)
    end
  end

  def cast(%{default: default}, raw) when is_integer(default) do
    case Integer.parse(String.trim(raw)) do
      {number, ""} -> settled(number, default)
      # Not an error: an emptied field is how a value is taken back.
      _other -> if String.trim(raw) == "", do: :default, else: :error
    end
  end

  def cast(%{default: default}, raw) when is_list(default) do
    case String.split(raw, ~r/[\s,]+/, trim: true) do
      # An emptied field is how a value is taken back, so it cannot also mean
      # "none of them" — a script wanting no items at all has that as its own
      # default anyway.
      [] -> :default
      words -> settled(words, default)
    end
  end

  def cast(%{default: default}, raw) when is_binary(default) do
    # Not trimmed — a selector or a message may end in a space while it is being
    # typed, and trimming would fight the field under the finger.
    settled(raw, default)
  end

  defp settled(value, default) when value == default, do: :default
  defp settled(value, _default), do: {:ok, value}
end
