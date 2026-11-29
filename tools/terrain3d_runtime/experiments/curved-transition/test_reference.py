import math,unittest
from transition import plan
class Tests(unittest.TestCase):
    def test_curved_signed(self):
        n=65; g=[0.]*(n*n); p=[(8,8),(24,8),(24,24)]
        for sign in (-1,1):
            v=plan(g,n,n,1,p,3,8*sign)
            self.assertEqual(v[8*n+24],4*sign)
            self.assertEqual(v[24*n+24],8*sign)
            self.assertNotIn(15*n+15,v)
            self.assertNotIn(27*n+24,v)
            self.assertEqual(g,[0.]*(n*n))
    def test_straight_profiles(self):
        n=65; g=[0.]*(n*n)
        for mode,quarter in enumerate((2,1.25,0,4)):
            v=plan(g,n,n,1,[(8,8),(24,8)],4,8,mode)
            self.assertAlmostEqual(v.get(8*n+12,0),quarter)
            self.assertEqual(v[8*n+24],8)
    def test_holes_limits(self):
        n=65; g=[0.]*(n*n); g[8*n+15]=math.nan
        v=plan(g,n,n,1,[(8,8),(24,8)],3,4)
        self.assertNotIn(8*n+15,v)
        with self.assertRaises(ValueError): plan(g,n,n,1,[(8,8),(8,8)],3,4)
        with self.assertRaises(ValueError): plan(g,n,n,1,[(8,8),(24,8)],3,4,9)
        with self.assertRaises(ValueError): plan(g,n,n,1,[(8,8),(24,8)],30,4)
    def test_topology_reject(self):
        n=65; g=[0.]*(n*n)
        for p in ([(8,8),(24,24),(8,24),(24,8)],[(8,8),(24,8),(10,9)],[(8,8),(24,8),(24,12),(8,12)]):
            with self.assertRaises(ValueError): plan(g,n,n,1,p,3,8)
        p=[(8,8),(24,8),(24,24),(40,24)]
        v=plan(g,n,n,1,p,3,9)
        self.assertEqual(v[24*n+40],9)
        self.assertEqual(v[8*n+24],3)
        self.assertEqual(v[24*n+24],6)
        self.assertNotIn(8*n+41,v)
if __name__=="__main__": unittest.main()
