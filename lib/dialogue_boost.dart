/// Dialogue boost: speech louder against music and effects. It only uses fixed gains, the studio's own
/// Dolby metadata and one gentle linear filter, so nothing pumps, breathes or distorts the way a
/// dynamic normalizer can (the TV's player doesn't include those filters anyway).
///
/// - Downmix: dialogue lives in the center channel of 5.1/7.1 mixes, and the standard stereo downmix
///   turns it down. This mixes the center in louder and the surrounds softer, then scales the whole mix
///   so it can never clip. The TV's audio output is stereo-only, so every surround track goes through it.
/// - Dolby dynamic range control: AC-3/E-AC-3 tracks carry the studio's own "night" gain instructions,
///   which mpv ignores unless asked.
/// - A soft dip around 80 Hz takes the boom out of scores and explosions without touching voices. Its phase
///   shift can raise a peak by under 1 dB, so the volume comes down 2 dB to match. mpv applies that
///   fallback gain in float, before the output conversion where clipping would happen.
const dialogueBoostOn = {
  'audio-channels': 'stereo',
  'audio-normalize-downmix': 'yes',
  'audio-swresample-o': 'center_mix_level=1.414,surround_mix_level=0.5,lfe_mix_level=0',
  'ad-lavc-drc': '1',
  'ad-lavc-o': 'drc_scale=1',
  'replaygain-fallback': '-2',
  'af': 'lavfi=[equalizer=f=80:t=o:w=1.5:g=-4]',
};
