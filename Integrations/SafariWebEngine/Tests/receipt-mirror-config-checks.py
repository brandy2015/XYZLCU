#!/usr/bin/env python3
import importlib.util
import plistlib
from pathlib import Path
import tempfile

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location("configure_mirror",ROOT/"configure-receipt-mirror.py")
module=importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
TEAM="TESTTEAM01"

def project(root, existing=False):
    root.mkdir()
    p=root/"XYZLCUWebLab.xcodeproj"
    p.mkdir()
    lines=[]
    for name,bundle in module.TARGETS.items():
        target=root/name
        target.mkdir()
        values={"PreserveMe":"value"}
        if existing and name.endswith("Extension"):values[module.KEY]="existing"
        (target/"Info.plist").write_bytes(plistlib.dumps(values))
        lines.extend([f'"PRODUCT_BUNDLE_IDENTIFIER": "{bundle}",',f'"INFOPLIST_FILE": "{name}/Info.plist",'])
    path=p/"project.xcproj"
    path.write_text("\n".join(lines))
    return path

def snapshot(root):
    return {str(p.relative_to(root)):p.read_bytes() for p in root.rglob("*") if p.is_file()}

def rejects(fn):
    try:fn()
    except ValueError:return True
    return False

def main():
    with tempfile.TemporaryDirectory(prefix="xyzlcu-mirror-config-") as tmp:
        base=Path(tmp);root=base/"valid"
        p=project(root)
        module.configure(root,TEAM)
        group=TEAM+".com.xyztech.xyzlcu.weblab.receipts"
        for name in module.TARGETS:
            info=plistlib.loads((root/name/"Info.plist").read_bytes())
            ent=plistlib.loads((root/name/"ReceiptMirror.entitlements").read_bytes())
            assert info=={"PreserveMe":"value",module.KEY:group}
            assert ent=={"com.apple.security.app-sandbox":True,"com.apple.security.application-groups":[group]}
            assert f'"CODE_SIGN_ENTITLEMENTS": "{name}/ReceiptMirror.entitlements",' in p.read_text()
        print("PASS exact dedicated group for both generated targets")
        before=snapshot(root)
        assert rejects(lambda:module.configure(root,TEAM)) and snapshot(root)==before
        print("PASS existing configuration never overwritten")
        invalid=base/"invalid";project(invalid)
        before=snapshot(invalid)
        assert rejects(lambda:module.configure(invalid,"wrong")) and snapshot(invalid)==before
        print("PASS invalid team refused before changes")
        partial=base/"partial";project(partial,existing=True)
        before=snapshot(partial)
        assert rejects(lambda:module.configure(partial,TEAM)) and snapshot(partial)==before
        print("PASS conflicting target refuses before modifying either target")
        print("RECEIPT_MIRROR_CONFIG_RESULT 4/4")

if __name__=="__main__":main()
