return {
	-- LSP Plugins
	{
		-- `lazydev` configures Lua LSP for your Neovim config, runtime and plugins
		-- used for completion, annotations and signatures of Neovim apis
		"folke/lazydev.nvim",
		ft = "lua",
		opts = {
			library = {
				-- Load luvit types when the `vim.uv` word is found
				{ path = "${3rd}/luv/library", words = { "vim%.uv" } },
			},
		},
	},
	{
		-- Main LSP Configuration
		"neovim/nvim-lspconfig",
		dependencies = {
			{ "mason-org/mason.nvim", opts = {} },
			"mason-org/mason-lspconfig.nvim",
			"WhoIsSethDaniel/mason-tool-installer.nvim",
			{ "j-hui/fidget.nvim", opts = {} },
			"saghen/blink.cmp",
		},
		config = function()
			vim.api.nvim_create_autocmd("LspAttach", {
				group = vim.api.nvim_create_augroup("lsp-attach", { clear = true }),
				callback = function(event)
					local map = function(keys, func, desc, mode)
						mode = mode or "n"
						vim.keymap.set(mode, keys, func, { buffer = event.buf, desc = "LSP: " .. desc })
					end

					map("grn", vim.lsp.buf.rename, "[R]e[n]ame")
					map("gd", require("telescope.builtin").lsp_definitions, "[G]oto [D]efinition")
					map("gD", vim.lsp.buf.declaration, "[G]oto [D]eclaration")
					map("gr", require("telescope.builtin").lsp_references, "[G]oto [R]eferences")
					map("gi", require("telescope.builtin").lsp_implementations, "[G]oto [I]mplementation")
					map("K", vim.lsp.buf.hover, "[H]over documentation")

					-- ELP hover is often sparse; use peek-definition on K instead
					local ft = vim.bo[event.buf].filetype
					if ft == "erlang" then
						map("K", function()
							require("goto-preview").goto_preview_definition()
						end, "Peek [D]efinition (Erlang)")
					end
					map("<leader>D", require("telescope.builtin").lsp_type_definitions, "[G]oto type [D]efinition")
					map("<leader>sS", require("telescope.builtin").lsp_document_symbols, "[S]earch document [S]ymbols")
					map(
						"<leader>sW",
						require("telescope.builtin").lsp_dynamic_workspace_symbols,
						"[S]earch [W]orkspace symbols"
					)

					-- code action needs multi-mode so set directly
					vim.keymap.set(
						{ "n", "x" },
						"gra",
						vim.lsp.buf.code_action,
						{ buffer = event.buf, desc = "LSP: Code [A]ction" }
					)

					local function client_supports_method(client, method, bufnr)
						if vim.fn.has("nvim-0.11") == 1 then
							return client:supports_method(method, bufnr)
						else
							return client.supports_method(method, { bufnr = bufnr })
						end
					end

					local client = vim.lsp.get_client_by_id(event.data.client_id)

					if
						client
						and client_supports_method(
							client,
							vim.lsp.protocol.Methods.textDocument_documentHighlight,
							event.buf
						)
					then
						local highlight_augroup = vim.api.nvim_create_augroup("lsp-highlight", { clear = false })

						vim.api.nvim_create_autocmd({ "CursorHold", "CursorHoldI" }, {
							buffer = event.buf,
							group = highlight_augroup,
							callback = vim.lsp.buf.document_highlight,
						})

						vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
							buffer = event.buf,
							group = highlight_augroup,
							callback = vim.lsp.buf.clear_references,
						})

						vim.api.nvim_create_autocmd("LspDetach", {
							group = vim.api.nvim_create_augroup("lsp-detach", { clear = true }),
							callback = function(event2)
								vim.lsp.buf.clear_references()
								vim.api.nvim_clear_autocmds({ group = "lsp-highlight", buffer = event2.buf })
							end,
						})
					end

					if
						client
						and client_supports_method(client, vim.lsp.protocol.Methods.textDocument_inlayHint, event.buf)
					then
						map("<leader>Th", function()
							vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = event.buf }))
						end, "[T]oggle inlay [H]ints")
					end
				end,
			})

			vim.diagnostic.config({
				severity_sort = true,
				float = { border = "rounded", source = "if_many" },
				underline = { severity = vim.diagnostic.severity.ERROR },
				signs = vim.g.have_nerd_font and {
					text = {
						[vim.diagnostic.severity.ERROR] = "󰅚 ",
						[vim.diagnostic.severity.WARN] = "󰀪 ",
						[vim.diagnostic.severity.INFO] = "󰋽 ",
						[vim.diagnostic.severity.HINT] = "󰌶 ",
					},
				} or {},
				virtual_text = false,
				virtual_lines = { only_current_line = true },
			})

			local capabilities = require("blink.cmp").get_lsp_capabilities()

			-- Give blink capabilities to every server, including the declarative
			-- Erlang configs in `lsp/` enabled from lua/lsp.lua.
			vim.lsp.config("*", { capabilities = capabilities })

			local nvim_profiles = os.getenv("NVIM_PROFILES") or ""
			local beam_active = nvim_profiles == "all" or nvim_profiles:find("beam", 1, true) ~= nil

			local mason_install = { "lua_ls" }
			if beam_active then
				table.insert(mason_install, "lexical")
			end

			local servers = {
				lua_ls = {
					settings = {
						Lua = {
							completion = {
								callSnippet = "Replace",
							},
						},
					},
				},
				lexical = {
					settings = {
						lexical = {
							dialyzerEnabled = true,
						},
					},
				},
			}

			require("mason-tool-installer").setup({ ensure_installed = { "stylua" } })

			require("mason-lspconfig").setup({
				ensure_installed = mason_install,
				automatic_installation = false,
				handlers = {
					function(server_name)
						local server = servers[server_name] or {}
						server.capabilities = vim.tbl_deep_extend("force", {}, capabilities, server.capabilities or {})
						require("lspconfig")[server_name].setup(server)
					end,
				},
			})
		end,
	},
	{ -- Autoformat
		"stevearc/conform.nvim",
		event = { "BufWritePre" },
		cmd = { "ConformInfo" },
		keys = {
			{
				"<leader>f",
				function()
					require("conform").format({ async = true, lsp_format = "fallback" })
				end,
				mode = "",
				desc = "[F]ormat buffer",
			},
		},
		opts = {
			notify_on_error = false,
			format_on_save = function(bufnr)
				local disable_filetypes = { c = true, cpp = true, erl = true }
				if disable_filetypes[vim.bo[bufnr].filetype] then
					return nil
				else
					return {
						timeout_ms = 500,
						lsp_format = "fallback",
					}
				end
			end,
			formatters_by_ft = {
				lua = { "stylua" },
			},
		},
	},

	{ -- Autocompletion
		"saghen/blink.cmp",
		version = "1.10.2",
		event = "VimEnter",
		dependencies = {
			"saghen/blink.lib",
			{
				"L3MON4D3/LuaSnip",
				version = "2.*",
				build = (function()
					if vim.fn.has("win32") == 1 or vim.fn.executable("make") == 0 then
						return
					end
					return "make install_jsregexp"
				end)(),
				dependencies = {},
				opts = {},
			},
			"folke/lazydev.nvim",
		},
		opts = {
			keymap = {
				["<C-k>"] = { "select_and_accept", "fallback" },
			},
			appearance = {
				nerd_font_variant = "mono",
			},
			completion = {
				accept = { auto_brackets = { enabled = false } },
				documentation = { auto_show = false, auto_show_delay_ms = 500 },
				menu = { auto_show = true },
				trigger = { show_on_keyword = true },
			},
			sources = {
				default = { "lsp", "path", "snippets", "lazydev" },
				providers = {
					lazydev = { module = "lazydev.integrations.blink", score_offset = 100 },
				},
			},
			snippets = { preset = "default" },
			fuzzy = { implementation = "lua" },
			signature = { enabled = true },
		},
	},

	{ -- Peek definition / references in a floating window
		"rmagatti/goto-preview",
		event = "LspAttach",
		opts = {
			width = 120,
			height = 25,
			border = "rounded",
			default_mappings = false, -- we set our own via LspAttach
		},
	},

	{
		"nvim-java/nvim-java",
		ft = "java",
		enabled = function()
			local nvim_profiles = os.getenv("NVIM_PROFILES") or ""
			return nvim_profiles == "all" or nvim_profiles:find("java", 1, true) ~= nil
		end,
		config = function()
			require("java").setup()
			vim.lsp.enable("jdtls")
		end,
	},
	{ "andreshazard/vim-freemarker" },
}
