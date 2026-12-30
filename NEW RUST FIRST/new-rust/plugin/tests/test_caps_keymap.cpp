#include "../caps_keymap_state.hpp"
#include <array>
#include <cassert>
#include <iostream>
#include <linux/input-event-codes.h>
#include <xkbcommon/xkbcommon.h>
using namespace std;
int main(){
 auto* ctx=xkb_context_new(XKB_CONTEXT_NO_FLAGS);
 xkb_rule_names rules{.rules=nullptr,.model=nullptr,.layout="us,mn",.variant=nullptr,.options="lv3:ralt_alt,caps:none"};
 auto* map=xkb_keymap_new_from_names(ctx,&rules,XKB_KEYMAP_COMPILE_NO_FLAGS);
 assert(map);
 const auto alt=1u<<xkb_keymap_mod_get_index(map,XKB_MOD_NAME_ALT);
 const auto shift=1u<<xkb_keymap_mod_get_index(map,XKB_MOD_NAME_SHIFT);
 const auto caps=1u<<xkb_keymap_mod_get_index(map,XKB_MOD_NAME_CAPS);
 auto check=[&](const char* label, unsigned oldMask, std::array<bool,KEY_MAX+1> pressed, unsigned expected, unsigned layout){
  auto* s=xkb_state_new(map);
  const auto depressed=restoreHeldDepressed(s,oldMask,[&](unsigned code){return pressed[code];});
  xkb_state_update_mask(s,depressed,0,caps,0,0,layout);
  auto actual=xkb_state_serialize_mods(s,XKB_STATE_MODS_DEPRESSED);
  std::cout<<label<<" initial="<<actual<<" expected="<<expected<<std::endl;
  assert(actual==expected);
  for(unsigned code=1;code<=KEY_MAX;++code)if(pressed[code])xkb_state_update_key(s,code+8,XKB_KEY_UP);
  actual=xkb_state_serialize_mods(s,XKB_STATE_MODS_DEPRESSED);
  std::cout<<label<<" released="<<actual<<std::endl;
  assert(actual==0);
  assert(xkb_state_serialize_mods(s,XKB_STATE_MODS_LOCKED)==caps);
  assert(xkb_state_serialize_layout(s,XKB_STATE_LAYOUT_EFFECTIVE)==layout);
  xkb_state_unref(s);
 };
 std::array<bool,KEY_MAX+1> held{};
 held[KEY_LEFTALT]=true;
 check("held Alt across rekey",alt,held,alt,0);
 held[KEY_RIGHTALT]=true;held[KEY_LEFTSHIFT]=true;
 check("two Alts and Shift across rekey",alt|shift,held,alt|shift,1);
 held={};
 check("stale Alt mask with no key held",alt,held,0,0);
 xkb_keymap_unref(map);xkb_context_unref(ctx);
}
