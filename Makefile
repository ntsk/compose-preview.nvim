TESTS_DIR := .tests
PLENARY := $(TESTS_DIR)/plenary.nvim

export XDG_STATE_HOME := $(CURDIR)/$(TESTS_DIR)/state

.PHONY: test e2e deps clean

test: deps
	nvim --headless --clean \
		-u tests/minimal_init.lua \
		-c "PlenaryBustedDirectory tests/ { minimal_init = 'tests/minimal_init.lua' }"

# Renders sample/ for real. Needs a JDK 21+, the Android SDK and the network.
e2e:
	nvim --headless --clean -l tests/e2e.lua

deps: $(PLENARY)

$(PLENARY):
	git clone --depth 1 https://github.com/nvim-lua/plenary.nvim $@

clean:
	rm -rf $(TESTS_DIR)
