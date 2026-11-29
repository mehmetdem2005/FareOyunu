import unittest,numpy as np,hashlib
from worldgen import tile,manifest,export_world
import tempfile,pathlib,json
class Tests(unittest.TestCase):
    def config(self):
        return {"width":79,"height":43,"spacing":.25,"seed":91,"forms":[{"kind":"hill","x":8,"z":5,"rx":4,"rz":3,"amplitude":10},{"kind":"basin","x":15,"z":5,"rx":2,"rz":2,"amplitude":4}]}
    def test_partition_and_order(self):
        c=self.config(); whole=tile(c,0,0,79,43)
        right=tile(c,31,0,48,43);left=tile(c,0,0,31,43)
        self.assertEqual(whole.tobytes(),np.hstack((left,right)).tobytes())
        self.assertEqual(whole.tobytes(),np.vstack((tile(c,0,0,79,11),tile(c,0,11,79,32))).tobytes())
        self.assertEqual(manifest(c)["sha256"],hashlib.sha256(whole.tobytes()).hexdigest())
        self.assertTrue(np.isfinite(whole).all())
    def test_seed_and_dimensions(self):
        c=self.config(); a=tile(c,0,0,79,43)
        c["seed"]+=1; self.assertNotEqual(a.tobytes(),tile(c,0,0,79,43).tobytes())
        c["width"]=12;c["height"]=8;c["spacing"]=1
        self.assertEqual(tile(c,0,0,12,8).shape,(8,12))
        with self.assertRaises(ValueError): tile(c,0,0,13,8)
    def test_export_and_no_overwrite(self):
        c=self.config()
        with tempfile.TemporaryDirectory() as tmp:
            a=pathlib.Path(tmp)/"a";b=pathlib.Path(tmp)/"b"
            m=export_world(c,a,7); other=export_world(c,b,13)
            raw=(a/"height.r32").read_bytes()
            self.assertEqual(raw,(b/"height.r32").read_bytes())
            self.assertEqual(m,other)
            self.assertEqual(m["sha256"],hashlib.sha256(raw).hexdigest())
            self.assertEqual(len(raw),79*43*4)
            self.assertEqual(json.loads((a/"world.json").read_text()),m)
            with self.assertRaises(FileExistsError): export_world(c,a)
            with self.assertRaises(ValueError): export_world(c,pathlib.Path(tmp)/"bad",0)
            self.assertFalse((pathlib.Path(tmp)/"bad").exists())
    def test_native_contract(self):
        from native_contract import adapt
        c=self.config();c["width"]=512;c["height"]=512
        with tempfile.TemporaryDirectory() as tmp:
            a=pathlib.Path(tmp)/"aligned"; export_world(c,a)
            m=adapt(a);self.assertEqual(m["regions"],1);self.assertEqual(m["samples"],512)
            with (a/"height.r32").open("ab") as f: f.write(b"x")
            with self.assertRaises(ValueError): adapt(a)
            c["width"]=513;b=pathlib.Path(tmp)/"unaligned";export_world(c,b)
            with self.assertRaises(ValueError): adapt(b)
if __name__=="__main__": unittest.main()
