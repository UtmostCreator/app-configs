"""The made-up computer that the Kopia tests run against."""

from pathlib import Path

import pytest
from kopia_box import Box


@pytest.fixture
def box(tmp_path: Path) -> Box:
    return Box(tmp_path)
