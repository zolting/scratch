"""Entry point frozen into release builds."""
import os
import sys

# The frozen runtime's loader path must not reach the user's agent CLIs.
original = os.environ.pop("LD_LIBRARY_PATH_ORIG", None)
if original:
    os.environ["LD_LIBRARY_PATH"] = original
elif sys.platform == "linux":
    os.environ.pop("LD_LIBRARY_PATH", None)
for name in [name for name in os.environ if name.startswith("_PYI_")]:
    del os.environ[name]

from agent_drafts import main  # noqa: E402

if __name__ == "__main__":
    main()
