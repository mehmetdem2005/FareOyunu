import unittest,tempfile,pathlib,hashlib,json
import numpy as np
from PIL import Image
from mipmaps import chain,generate
from fetch_polyhaven import CATALOG
class Tests(unittest.TestCase):
    def test_catalog(self):
        ids=[m["id"] for c in CATALOG for m in c["materials"]]
        self.assertEqual(len(ids),20);self.assertEqual(len(ids),len(set(ids)))
        self.assertNotIn("rocky_terrain",ids)
        self.assertTrue(all(m["name_tr"] and m["license"]=="CC0-1.0" for c in CATALOG for m in c["materials"]))
    def test_mips(self):
        a=np.zeros((1024,1024,4),np.uint8);a[:,1::2,:3]=255;a[:,1::2,3]=255
        n=np.zeros_like(a);n[:]=[128,128,255,100];n[:,1::2,:3]=[255,128,128]
        aa=chain(a,"albedo_height");nn=chain(n,"normal_roughness")
        self.assertTrue(np.array_equal(a,aa[0]))
        self.assertEqual([x.shape[0] for x in aa],[1024,512,256,128,64,32,16,8,4,2,1])
        self.assertEqual(aa[1][0,0].tolist(),[188,188,188,128])
        self.assertEqual(nn[1][0,0,3],100)
        self.assertAlmostEqual(np.linalg.norm(nn[1][0,0,:3].astype(float)/127.5-1),1,delta=.02)
        with tempfile.TemporaryDirectory() as tmp:
            p=pathlib.Path(tmp)
            Image.fromarray(a).save(p/"albedo_height.png");Image.fromarray(n).save(p/"normal_roughness.png")
            m=generate(p,p/"mips")
            for d in m.values():
                raw=(p/"mips"/d["file"]).read_bytes()
                self.assertEqual(len(raw),5592404)
                self.assertEqual(hashlib.sha256(raw).hexdigest(),d["sha256"])
                for l in d["levels"]:
                    self.assertEqual(hashlib.sha256(raw[l["offset"]:l["offset"]+l["bytes"]]).hexdigest(),l["sha256"])
if __name__=="__main__": unittest.main()
