# Input audit: non-table gameplay screens

Checked from code and the live layout functions at 844x390, 390x844, 360x640, 1280x720, 1920x1080 (Tests/InputAuditTests.lua).
Zones used: Roblox menu and chat icons = top left 104 x 44 px (the main ScreenGui ignores the GUI inset).

## Fixed
- Round Select: Select and Skip were 4 px apart (mis-tap); now 8 px (SKIP_GAP 8, TARGET_GAP 4 so the card height is unchanged).
- Daily strip sat 3.8 px under Skip on a short phone; strip margin is 6 px under 460 px high (Skip keeps 8 px).
- Run Over: buttons were 8 px apart before the panel scaled down (5.6 to 6.6 px real); BTN_GAP now grows in computeTouch so the gap is 8 px after scaling.
- Counter tabs sat under the Roblox menu and chat icons on every phone size; they now start at x 108 (HUD_CLEAR_X).
- Double tap safety: new Engine/PendingGate (one send per key or group while pending, timeout frees a refused request).
  Choice screens (Patron pick, Blessing, Night boon, reward, event, Skip): one pick per decision, opens on a new choice or after 2.5 s
  (was a 0.4 s lock, a slow double tap sent two picks). Counter: Reroll (0.6 s), each buy, sell Patron, sell and use Recipe, pack
  Confirm / Skip Pack / Make room share one send. Round Select: Skip question opens once; a refused Select or Skip frees after 4 s.
- Keyboard and controller: Engine/GamepadFocus maps arrows and Return, Space, KeypadEnter. Client/GamepadMenuNav.addScope registers
  Round Select (A or Return with nothing focused presses Select) and the Counter; Choice screens carry KeyNav. D-pad ring, A and Return work on
  Round Select, Counter, Patron pick, Blessing, Night boon (popups already worked). Reachability of every Select and Skip is tested.

## Left (not fixed, with reason)
- Counter: Next boss plate 5 px from the offer cards and 3 px from the corner icons at 844x390, 6 px from the icons on portrait phones;
  offer cards 7 px apart on portrait (layout rects, the live cards sit 16 px apart; the plate and icons are not buttons). Needs a Counter re-layout.
- Counter tabs on portrait phones now start right of the HUD but are narrower (about 250 px at 360); tab label fit not seen on a device.
- Studio Go tab (left 60 px): Round Select cards, This Night popup, road buttons, Run Over and Counter props overlap it on phone widths because the
  content needs the full width; Studio only, not checked by a test.
- Pack screen standard card "replaced" ghost preview is hover only (cosmetic); the card tip itself has a tap alternative (TouchHelp).
- Map event panels, Victory and Night boon pick use the same gate or their own pending flags; no layout rects to test beyond the above.
- Not verified: real phone touch, GuiService selection (the ring is custom, not Roblox Selection), Studio Play.
