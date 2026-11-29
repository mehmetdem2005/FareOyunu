import unittest,numpy as np,hashlib
from worldgen import tile,manifest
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
if __name__=="__main__": unittest.main()
