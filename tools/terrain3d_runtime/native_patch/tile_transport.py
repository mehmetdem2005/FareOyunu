#!/usr/bin/env python3
"""R2b3a: optional native tiled texture transport; no live terrain binding.
Run after pack_rf.py and brush_batch.py on pinned Terrain3D.
"""
from pathlib import Path
import sys
root=Path(sys.argv[1])
def edit(path,a,b):
    p=root/path
    s=p.read_text()
    if s.count(a)!=1:
        raise RuntimeError(f"Unexpected anchor {path}: {a!r}")
    p.write_text(s.replace(a,b))

edit("src/generated_texture.cpp", "#include <godot_cpp/variant/packed_byte_array.hpp>", "#include <godot_cpp/variant/packed_byte_array.hpp>\\n#include <cstring>")
edit("src/generated_texture.h","bool _packed_rf = false;","bool _packed_rf = false;\n\tbool _tiled_rf = false;")
edit("src/generated_texture.h","RID create(const TypedArray<Image> &p_layers, bool p_packed_rf = false);", """RID create(const TypedArray<Image> &p_layers, bool p_packed_rf = false, bool p_tiled_rf = false);
	bool tf_is_tiled() const { return _tiled_rf; }
	int tf_update_tiles(const Ref<Image> &p_image, int p_layer, int p_mask, bool bulk_stage = false);""")
edit("src/generated_texture.cpp","void GeneratedTexture::clear() {\n\t_packed_rf = false;",r"""// 512 RF source remains authoritative. Tile extraction is byte preserving;
// no per-pixel color conversion and no driver-specific API.
static Ref<Image> tf_pack_height_tile(const Ref<Image> &source, int slot) {
	if (source.is_null() || source->get_format()!=Image::FORMAT_RF ||
			source->get_width()!=512 || source->get_height()!=512 || source->has_mipmaps() ||
			slot<0 || slot>=4) return Ref<Image>();
	const Rect2i rect(Vector2i((slot%2)*256,(slot/2)*256),Vector2i(256,256));
	const Ref<Image> tile=source->get_region(rect);
	return tf_pack_rf(tile);
}
void GeneratedTexture::clear() {
	_packed_rf = false;
	_tiled_rf = false;""")
edit("src/generated_texture.cpp","RID GeneratedTexture::create(const TypedArray<Image> &p_layers, bool p_packed_rf) {\n\t_packed_rf = p_packed_rf;",r"""RID GeneratedTexture::create(const TypedArray<Image> &p_layers, bool p_packed_rf, bool p_tiled_rf) {
	_packed_rf = p_packed_rf;
	_tiled_rf = false;
	// Explicit opt-in only. Never reinterpret non-RF or non-512 images.
	if (p_tiled_rf && p_packed_rf && p_layers.size()>0 && p_layers.size()<=64) {
		TypedArray<Image> tiles;
		bool valid=true;
		for (int layer=0;layer<p_layers.size() && valid;++layer) {
			const Ref<Image> source=p_layers[layer];
			for (int slot=0;slot<4;++slot) {
				const Ref<Image> tile=tf_pack_height_tile(source,slot);
				if (tile.is_null()) { valid=false; break; }
				tiles.push_back(tile);
			}
		}
		if (valid) {
			_rid=RS->texture_2d_layered_create(tiles,RenderingServer::TEXTURE_LAYERED_2D_ARRAY);
			if (_rid.is_valid()) {
				_tiled_rf=true;
				_dirty=false;
				_size=p_layers.size(); // retain logical region count
				return _rid;
			}
		}
	}
	// Existing complete-layer creation remains the fallback.""")
edit("src/generated_texture.cpp","void GeneratedTexture::update(const Ref<Image> &p_image, const int p_layer) {",r"""int GeneratedTexture::tf_update_tiles(const Ref<Image> &p_image, int p_layer, int p_mask, bool bulk_stage) {
	if (!_tiled_rf || !_rid.is_valid() || p_layer<0 || p_layer>=_size || p_mask<0 || p_mask>15)
		return -1;
	// Stage every selected tile before enqueuing any upload.
	Ref<Image> tiles[4];
	// Only test bulk staging when all four tiles must be sent. One
	// authoritative RF snapshot, row-wise copies directly to RGBA8.
	if (bulk_stage && p_mask==15 && p_image.is_valid() &&
			p_image->get_format()==Image::FORMAT_RF && p_image->get_size()==Vector2i(512,512) &&
			!p_image->has_mipmaps()) {
		const PackedByteArray source=p_image->get_data();
		if (source.size()==512*512*4) {
			const uint8_t *src=source.ptr();
			for (int slot=0;slot<4;++slot) {
				PackedByteArray bytes;
				if (bytes.resize(256*256*4)!=OK) return -1;
				uint8_t *dst=bytes.ptrw();
				const int x=(slot%2)*256,y=(slot/2)*256;
				for (int row=0;row<256;++row)
					std::memcpy(dst+row*256*4,src+((y+row)*512+x)*4,256*4);
				tiles[slot]=Image::create_from_data(256,256,false,Image::FORMAT_RGBA8,bytes);
				if (tiles[slot].is_null()) return -1;
			}
		}
	}
	for (int slot=0;slot<4;++slot) if ((p_mask & (1<<slot)) && tiles[slot].is_null()) {
		tiles[slot]=tf_pack_height_tile(p_image,slot);
		if (tiles[slot].is_null()) return -1;
	}
	int count=0;
	for (int slot=0;slot<4;++slot) if (tiles[slot].is_valid()) {
		RS->texture_2d_update(_rid,tiles[slot],4*p_layer+slot);
		++count;
	}
	return count;
}

void GeneratedTexture::update(const Ref<Image> &p_image, const int p_layer) {
	if (_tiled_rf) {
		ERR_FAIL_COND(tf_update_tiles(p_image,p_layer,15)<0);
		return;
	}""")
edit("src/terrain_3d_data.h","int tf_publish_height_batch(const Dictionary &masks);",r"""int tf_publish_height_batch(const Dictionary &masks);
	static Dictionary tf_probe_tile_transport(const TypedArray<Image> &initial,const TypedArray<Image> &updated,const PackedInt32Array &masks,bool request_tiles,bool bulk_stage);""")
edit("src/terrain_3d_data.cpp","int Terrain3DData::tf_publish_height_batch(const Dictionary &masks) {",r"""// Isolated CI probe: never uses a terrain instance or its live RID.
Dictionary Terrain3DData::tf_probe_tile_transport(const TypedArray<Image> &initial,const TypedArray<Image> &updated,const PackedInt32Array &masks,bool request_tiles,bool bulk_stage) {
	Dictionary out;
	out["error"]="Invalid tile probe.";
	if (initial.size()<1 || initial.size()>64 || updated.size()!=initial.size() || masks.size()!=initial.size()) return out;
	for (int i=0;i<initial.size();++i) {
		const Ref<Image> a=initial[i],b=updated[i];
		if (a.is_null() || b.is_null() || a->get_format()!=Image::FORMAT_RF || b->get_format()!=Image::FORMAT_RF ||
				a->get_size()!=b->get_size() || a->has_mipmaps() || b->has_mipmaps() || masks[i]<0 || masks[i]>15) return out;
	}
	GeneratedTexture probe;
	const RID rid=probe.create(initial,true,request_tiles);
	if (!rid.is_valid()) { probe.clear(); return out; }
	const bool tiled=probe.tf_is_tiled();
	int count=0;
	int64_t bytes=0;
	bool valid=true;
	const auto start=std::chrono::steady_clock::now();
	for (int i=0;i<updated.size();++i) if (masks[i]) {
		const Ref<Image> source=updated[i];
		if (tiled) {
			const int uploaded=probe.tf_update_tiles(source,i,masks[i],bulk_stage);
			if (uploaded<0) { valid=false; break; }
			count+=uploaded;
			bytes+=int64_t(uploaded)*256*256*4;
		} else {
			probe.update(source,i);
			++count;
			bytes+=int64_t(source->get_width())*source->get_height()*4;
		}
	}
	const int64_t submit_us=std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now()-start).count();
	// Read back every layer including unchanged tiles, checking exact bytes.
	if (valid) for (int i=0;i<updated.size() && valid;++i) {
		const Ref<Image> source=updated[i];
		for (int slot=0;slot<(tiled?4:1);++slot) {
			const Ref<Image> expected=tiled?source->get_region(Rect2i(Vector2i((slot%2)*256,(slot/2)*256),Vector2i(256,256))):source;
			const Ref<Image> actual=RS->texture_2d_layer_get(rid,tiled?4*i+slot:i);
			if (actual.is_null() || actual->get_format()!=Image::FORMAT_RGBA8 || actual->get_size()!=expected->get_size()) { valid=false; break; }
			const PackedByteArray a=actual->get_data(),b=expected->get_data();
			if (a.size()!=b.size() || std::memcmp(a.ptr(),b.ptr(),a.size())!=0) { valid=false; break; }
		}
	}
	probe.clear();
	out["error"]=valid?"":"Tile probe readback mismatch.";
	out["tiled"]=tiled;
	out["layers"]=count;
	out["bytes"]=bytes;
	out["submit_us"]=submit_us;
	return out;
}

int Terrain3DData::tf_publish_height_batch(const Dictionary &masks) {""")
edit("src/terrain_3d_data.cpp",'ClassDB::bind_method(D_METHOD("tf_write_brush","values","cached","coalesce","keep_mesh_target","reuse_exact","raw_validate"),',r'''ClassDB::bind_static_method("Terrain3DData",D_METHOD("tf_probe_tile_transport","initial","updated","masks","request_tiles","bulk_stage"), &Terrain3DData::tf_probe_tile_transport, DEFVAL(false));
	ClassDB::bind_method(D_METHOD("tf_write_brush","values","cached","coalesce","keep_mesh_target","reuse_exact","raw_validate"),''')
print("TF_NATIVE_TILE_TRANSPORT_PATCH_APPLIED")
