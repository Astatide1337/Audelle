from importlib.metadata import version

import pytest
from packaging.version import Version


@pytest.mark.parametrize("package, minimum", [("filelock", "4.3.0"), ("urllib3", "2.8.0")])
def test_security_fixes_for_issue_16(package, minimum):
    assert Version(version(package)) >= Version(minimum)
