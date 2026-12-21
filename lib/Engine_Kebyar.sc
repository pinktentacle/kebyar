// Engine_Kebyar — a Balinese gong kebyar.
//
// Every keyed instrument but the ugal comes in pairs tuned a few hertz
// apart, the pengumbang and the pengisep: each stroke here sounds both, so
// the pair beats (the ombak, the shimmer of a gamelan) and the two sit a
// little apart in the stereo field. A key rings as its bronze rings (a
// fundamental lifted by the bamboo tube below, a few inharmonic partials
// that fade faster) until the player's hand damps it: the script says how
// long, since in an interlocking figure each player damps a key as the
// next is struck.
//
// The strike is a pulse whose length is the mallet's contact time: a hard
// wooden gangsa mallet brings out every partial, the padded mallets of the
// calung, the jegogan and the gongs only the low ones. The pulse has unit
// area, so a resonator answers it with an amplitude near 1 below the
// corner and less above.
//
// Each command ends with a delay in seconds, 0 for at once (the script
// sends every stroke at its moment from its own clock, which keeps time on
// the audio clock; a delay puts a time tag on the bundle instead, for a
// client whose clock agrees with the server's).
//
//   bar(family, freq, amp, dur, pan, delay)   1 ugal 2 pemade 3 kantilan
//                                             4 penyacah 5 calung 6 jegogan
//   pot(freq, amp, dur, mute, pan, delay)     a reyong kettle (mute: cek)
//   gong(kind, amp, delay)                    1 gong wadon 2 gong lanang
//                                             3 kempur 4 klentong 5 kempli
//   drum(stroke, amp, delay)                  1 dag 2 de 3 pek 4 tut 5 pak 6 dug
//   ceng(kind, amp, delay)                    1 closed 2 open
//   suling(freq, amp, delay)                  the flute; amp 0 stops it
//   ombak(hz)     the gangsa's beat rate; the rest scale with it
//   space(x), level(x)
//
// The keys ring long, as bronze over bamboo does: a few dB a second, so a
// held stroke shimmers for seconds before the hand stops it.

Engine_Kebyar : CroneEngine {
	var grp, bus, master, suling, ombak = 7.8;
	var barNames, barBeats, drums, gongs;

	*new { arg context, doneCallback;
		^super.new(context, doneCallback);
	}

	// now, or on the server's clock d seconds from now
	sched { arg d, func;
		if (d > 0.0005) { context.server.makeBundle(d, func) } { context.server.makeBundle(nil, func) };
	}

	alloc {
		var s = context.server;

		// a bronze key over its tube, played by a pair (or by one, the ugal)
		var bar = { arg name, ratios, ramps, rdec, ring, contact, click, damp, pair, width;
			SynthDef(name, {
				var freq = \freq.kr(440), amp = \amp.kr(0.2), dur = \dur.kr(1), pan = \pan.kr(0), beat = \beat.kr(6);
				var att = contact * 0.25;
				var imp = Impulse.ar(0);
				var pulse = Decay2.ar(imp, att, contact) * (6.908 / ((contact - att) * SampleRate.ir));
				var dec = rdec * ring;
				var tick = BPF.ar(WhiteNoise.ar(1), 3600, 0.7) * Decay2.ar(imp, 0.0002, 0.004) * click;
				var um = Mix(Ringz.ar(pulse * ramps, (ratios * freq).min(18000), dec)) + tick;
				var env = EnvGen.kr(Env([1, 1, 0], [dur, damp], [0, -3]), doneAction: 2);
				var sig;
				if (pair > 0) {
					var is = Mix(Ringz.ar(pulse * ramps, (ratios * (freq + beat)).min(18000), dec)) + tick;
					sig = Pan2.ar(um, (pan - width).clip(-1, 1)) + Pan2.ar(is, (pan + width).clip(-1, 1));
				} {
					sig = Pan2.ar(um * 1.6, pan);
				};
				Out.ar(\out.kr(0), sig * (env * amp));
			}).add;
		};

		// name, partial ratios, their strengths, their ring times (x ring),
		// ring (s), mallet contact (s), the wood's tick, the hand's damping
		// time (s), paired, the pair's spread
		bar.(\kb_ugal, [1, 2.74, 5.18, 8.3], [1, 0.75, 0.3, 0.14], [1, 0.45, 0.15, 0.08], 9, 0.0006, 0.3, 0.08, 0, 0);
		bar.(\kb_pemade, [1, 2.74, 5.18, 8.3], [1, 0.85, 0.35, 0.18], [1, 0.45, 0.15, 0.08], 8, 0.0004, 0.45, 0.05, 1, 0.16);
		bar.(\kb_kantilan, [1, 2.74, 5.18, 8.3], [1, 0.8, 0.3, 0.15], [1, 0.45, 0.15, 0.08], 6, 0.0003, 0.45, 0.04, 1, 0.16);
		bar.(\kb_penyacah, [1, 2.82, 5.4, 8.8], [1, 0.2, 0.06, 0.02], [1, 0.2, 0.08, 0.04], 9, 0.0015, 0.08, 0.12, 1, 0.2);
		bar.(\kb_calung, [1, 2.86, 5.6, 9.1], [1, 0.15, 0.04, 0.01], [1, 0.2, 0.08, 0.04], 12, 0.003, 0.03, 0.18, 1, 0.25);
		bar.(\kb_jegogan, [1, 2.9, 5.7, 9.2], [1, 0.1, 0.03, 0.01], [1, 0.2, 0.08, 0.04], 18, 0.005, 0, 0.3, 1, 0.3);
		barNames = [\kb_ugal, \kb_pemade, \kb_kantilan, \kb_penyacah, \kb_calung, \kb_jegogan];
		// beat rate of each family as a share of the gangsa's: a Balinese
		// tuner keeps it nearly the same number of hertz from top to bottom
		barBeats = [0, 1, 1.12, 1, 1.03, 0.85];

		// a reyong kettle: open it rings, muted (cek) it is the stick's click
		SynthDef(\kb_pot, {
			var freq = \freq.kr(600), amp = \amp.kr(0.2), dur = \dur.kr(1), pan = \pan.kr(0), mute = \mute.kr(0);
			var contact = 0.0009, att = contact * 0.25;
			var imp = Impulse.ar(0);
			var pulse = Decay2.ar(imp, att, contact) * (6.908 / ((contact - att) * SampleRate.ir));
			var ring = (1.8 * (1 - mute)) + (0.035 * mute);
			var sig = Mix(Ringz.ar(pulse * [1, 0.1, 0.32, 0.18, 0.07], ([1, 1.52, 2.04, 2.93, 4.12] * freq).min(18000),
				[1, 0.4, 0.6, 0.35, 0.2] * ring));
			var chek = BPF.ar(WhiteNoise.ar(1), 2600, 1.2) * Decay2.ar(imp, 0.0003, 0.025) * mute * 1.5;
			var env = EnvGen.kr(Env([1, 1, 0], [dur, 0.06], [0, -3]), doneAction: 2);
			Out.ar(\out.kr(0), Pan2.ar((sig + chek) * (env * amp), pan));
		}).add;

		// the hanging gongs: a soft mallet, a pitch that sags a little after
		// the blow, and the two strongest modes paired a few hertz apart, the
		// gong's wave. Each gong has its own modes.
		SynthDef(\kb_gong, {
			var freq = \freq.kr(64), amp = \amp.kr(0.5), ring = \ring.kr(12), beat = \beat.kr(2.5);
			var contact = \contact.kr(0.012), glide = \glide.kr(0.012), pan = \pan.kr(0.4), hard = \hard.kr(0);
			var att = contact * 0.3;
			var imp = Impulse.ar(0);
			var pulse = Decay2.ar(imp, att, contact) * (6.908 / ((contact - att) * SampleRate.ir));
			var f = freq * (1 + (glide * EnvGen.kr(Env([1, 0], [0.9], -3))));
			var ratios = \ratios.kr([1, 2.01, 2.97, 4.13, 5.51, 6.93]);
			var ramps = \ramps.kr([1, 0.4, 0.25, 0.12, 0.06, 0.03]) + (hard * [0, 0, 0, 0.2, 0.15, 0.1]);
			var rdec = \rdec.kr([1, 0.6, 0.4, 0.25, 0.15, 0.1]);
			var a = Mix(Ringz.ar(pulse * ramps, (ratios * f).min(18000), rdec * ring));
			var b = Mix(Ringz.ar(pulse * ramps[0..1], ratios[0..1] * (f + beat), rdec[0..1] * ring));
			Line.kr(0, 0, ring * 1.05, doneAction: 2);
			Out.ar(\out.kr(0), Pan2.ar((a + (b * 0.9)) * (0.6 * amp), pan));
		}).add;

		// the kempli: a small gong lying flat, struck and damped at once
		SynthDef(\kb_kempli, {
			var freq = \freq.kr(540), amp = \amp.kr(0.2), pan = \pan.kr(0);
			var contact = 0.0015, att = contact * 0.25, imp = Impulse.ar(0);
			var pulse = Decay2.ar(imp, att, contact) * (6.908 / ((contact - att) * SampleRate.ir));
			var sig = Mix(Ringz.ar(pulse * [1, 0.35, 0.2], [1, 2.42, 3.6] * freq, [0.18, 0.08, 0.05]));
			sig = sig + (BPF.ar(WhiteNoise.ar(1), 1800, 1) * Decay2.ar(imp, 0.0003, 0.012) * 0.4);
			Line.kr(0, 0, 0.4, doneAction: 2);
			Out.ar(\out.kr(0), Pan2.ar(sig * amp, pan));
		}).add;

		// the kendang: a membrane's modes, a pitch that drops as the skin
		// settles, the slap of a hand or the knock of the mallet
		SynthDef(\kb_drum, {
			var f0 = \f0.kr(100), drop = \drop.kr(0.25), dropT = \dropT.kr(0.05), ring = \ring.kr(0.4);
			var tone = \tone.kr(1), slap = \slap.kr(0), slapF = \slapF.kr(2000), contact = \contact.kr(0.002);
			var amp = \amp.kr(0.5), pan = \pan.kr(0);
			var att = contact * 0.25, imp = Impulse.ar(0);
			var pulse = Decay2.ar(imp, att, contact) * (6.908 / ((contact - att) * SampleRate.ir));
			var f = f0 * (1 + (drop * EnvGen.kr(Env([1, 0], [dropT], -4))));
			var ramps = [1, 0.5 * tone, 0.35 * tone, 0.3 * tone, 0.2 * tone, 0.15 * tone];
			var sig = Mix(Ringz.ar(pulse * ramps, [1, 1.59, 2.14, 2.30, 2.65, 2.92] * f, [1, 0.5, 0.4, 0.35, 0.3, 0.25] * ring));
			var n = BPF.ar(WhiteNoise.ar(1), slapF, 0.9) * Decay2.ar(imp, 0.0004, 0.03) * slap;
			Line.kr(0, 0, (ring * 1.2) + 0.1, doneAction: 2);
			Out.ar(\out.kr(0), Pan2.ar((sig + n) * amp, pan));
		}).add;

		// the rincik: small cymbals, closed (a dry chatter) or open (a crash)
		SynthDef(\kb_ceng, {
			var amp = \amp.kr(0.2), open = \open.kr(0), pan = \pan.kr(0.3);
			var imp = Impulse.ar(0);
			var ring = 0.07 + (open * 1.1);
			var exc = WhiteNoise.ar(1) * Decay2.ar(imp, 0.0003, 0.003 + (open * 0.004)) * (0.07 / ring).sqrt;
			var freqs = [2950, 3580, 4120, 4870, 5370, 6020, 6890, 7740, 8530, 9610] * Rand(0.97, 1.03);
			var sig = Mix(Ringz.ar(exc * 0.08, freqs, Array.series(10, 1, -0.06) * ring));
			var hiss = HPF.ar(WhiteNoise.ar(1), 6000) * Decay2.ar(imp, 0.001, 0.02 + (open * 0.5)) * 0.12;
			Line.kr(0, 0, ring + 0.3, doneAction: 2);
			Out.ar(\out.kr(0), Pan2.ar((sig + hiss) * amp, pan));
		}).add;

		// the suling: a bamboo flute, one held voice that slides between notes
		SynthDef(\kb_suling, {
			var gate = \gate.kr(0), amp = \amp.kr(0.15).lag(0.08);
			var freq = \freq.kr(800).lag(\glide.kr(0.05));
			var trig = \t_note.tr(0);
			var vib = SinOsc.kr(5.4, 0, 0.007 * EnvGen.kr(Env([0, 0, 1], [0.22, 0.6]), trig));
			var f = freq * (1 + vib);
			var env = EnvGen.kr(Env.asr(0.05, 1, 0.3), gate) * amp;
			var tone = SinOsc.ar(f) + SinOsc.ar(f * 2, 0, 0.16) + SinOsc.ar(f * 3, 0, 0.05);
			var breath = BPF.ar(PinkNoise.ar(1), f * 1.5, 0.7) * 0.22;
			var chiff = BPF.ar(WhiteNoise.ar(1), f * 3, 0.5) * Decay2.ar(T2A.ar(trig), 0.002, 0.05) * 0.3;
			var sig = LPF.ar(tone + breath + chiff, 6000) * env;
			// (Amplitude.kr on an audio input runs its times 64 times too fast)
			DetectSilence.kr(A2K.kr(Amplitude.ar(sig, 0.01, 0.2)) + Trig1.kr(trig + gate, 0.1), 0.00002, 0.5, doneAction: 1);
			Out.ar(\out.kr(0), Pan2.ar(sig, -0.1));
		}).add;

		// the pavilion's air, and a limiter
		SynthDef(\kb_master, {
			var sig = In.ar(\in.kr(0), 2);
			var verb = FreeVerb2.ar(sig[0], sig[1], 1, 0.55, 0.35);
			sig = sig + (verb * \space.kr(0.22));
			sig = Limiter.ar(LeakDC.ar(sig) * \level.kr(1), 0.95, 0.01);
			Out.ar(\out.kr(0), sig);
		}).add;

		// the kendang's strokes: wadon (the lower drum) and lanang
		drums = [
			// dag: the wadon's big head, the mallet
			[\f0, 118, \drop, 0.3, \dropT, 0.06, \ring, 0.45, \tone, 0.55, \slap, 0.25, \slapF, 900, \contact, 0.0025, \pan, -0.22],
			// de: lighter
			[\f0, 124, \drop, 0.15, \dropT, 0.04, \ring, 0.25, \tone, 0.5, \slap, 0.15, \slapF, 1100, \contact, 0.003, \pan, -0.22],
			// pek: the wadon's small head, the left hand
			[\f0, 310, \drop, 0.1, \dropT, 0.02, \ring, 0.09, \tone, 0.8, \slap, 0.9, \slapF, 2300, \contact, 0.0012, \pan, -0.22],
			// tut: the lanang, a closed stroke
			[\f0, 165, \drop, 0.1, \dropT, 0.03, \ring, 0.08, \tone, 0.4, \slap, 0.2, \slapF, 1200, \contact, 0.003, \pan, -0.08],
			// pak: the lanang's small head, a slap
			[\f0, 420, \drop, 0.08, \dropT, 0.02, \ring, 0.06, \tone, 0.9, \slap, 1.1, \slapF, 2900, \contact, 0.0008, \pan, -0.08],
			// dug: the lanang, open
			[\f0, 150, \drop, 0.25, \dropT, 0.05, \ring, 0.4, \tone, 0.55, \slap, 0.2, \slapF, 1000, \contact, 0.0022, \pan, -0.08]
		];

		// the gong wadon's modes were measured: its octave (2.0) sounds
		// louder than its fundamental, with two weak modes between
		gongs = [
			[\kb_gong, [\freq, 64.6, \ring, 14, \beat, 2.2, \contact, 0.014, \glide, 0.012, \pan, 0.45,
				\ratios, [1, 2.0, 1.548, 1.902, 2.97, 4.13], \ramps, [0.4, 1.2, 0.22, 0.18, 0.08, 0.04],
				\rdec, [1, 0.85, 0.9, 0.8, 0.3, 0.2]]],
			[\kb_gong, [\freq, 70.9, \ring, 11, \beat, 2.8, \contact, 0.012, \glide, 0.012, \pan, 0.55]],
			[\kb_gong, [\freq, 107.7, \ring, 7, \beat, 3.2, \contact, 0.009, \glide, 0.008, \pan, 0.5]],
			[\kb_gong, [\freq, 452, \ring, 2.8, \beat, 4.5, \contact, 0.0025, \glide, 0.004, \hard, 0.6, \pan, 0.4]],
			[\kb_kempli, [\freq, 787, \pan, 0.05]]
		];

		s.sync;

		bus = Bus.audio(s, 2);
		grp = Group.tail(context.xg);
		s.sync;
		suling = Synth.tail(grp, \kb_suling, [\out, bus]);
		master = Synth.tail(context.xg, \kb_master, [\in, bus, \out, context.out_b]);

		this.addCommand("bar", "ifffff", { arg msg;
			var i = (msg[1].asInteger - 1).clip(0, 5);
			var args = [\out, bus, \freq, msg[2], \amp, msg[3], \dur, msg[4], \pan, msg[5], \beat, barBeats[i] * ombak];
			this.sched(msg[6], { Synth.head(grp, barNames[i], args) });
		});

		this.addCommand("pot", "ffffff", { arg msg;
			var args = [\out, bus, \freq, msg[1], \amp, msg[2], \dur, msg[3], \mute, msg[4], \pan, msg[5]];
			this.sched(msg[6], { Synth.head(grp, \kb_pot, args) });
		});

		this.addCommand("gong", "iff", { arg msg;
			var g = gongs[(msg[1].asInteger - 1).clip(0, 4)];
			var args = [\out, bus, \amp, msg[2]] ++ g[1];
			this.sched(msg[3], { Synth.head(grp, g[0], args) });
		});

		this.addCommand("drum", "iff", { arg msg;
			var args = [\out, bus, \amp, msg[2]] ++ drums[(msg[1].asInteger - 1).clip(0, 5)];
			this.sched(msg[3], { Synth.head(grp, \kb_drum, args) });
		});

		this.addCommand("ceng", "iff", { arg msg;
			var args = [\out, bus, \amp, msg[2], \open, if (msg[1].asInteger > 1) { 1 } { 0 }];
			this.sched(msg[3], { Synth.head(grp, \kb_ceng, args) });
		});

		// a note slurs from the last one; the gate before the wake-up, in one
		// bundle, so a paused voice cannot pause again before it hears it
		this.addCommand("suling", "fff", { arg msg;
			if (msg[2] > 0) {
				this.sched(msg[3], {
					suling.set(\freq, msg[1], \amp, msg[2], \gate, 1, \t_note, 1);
					suling.run(true);
				});
			} {
				this.sched(msg[3], { suling.set(\gate, 0) });
			};
		});

		this.addCommand("ombak", "f", { arg msg; ombak = msg[1].max(0) });
		this.addCommand("space", "f", { arg msg; master.set(\space, msg[1]) });
		this.addCommand("level", "f", { arg msg; master.set(\level, msg[1]) });
	}

	free {
		if (master.notNil) { master.free; master = nil };
		if (grp.notNil) { grp.free; grp = nil; suling = nil };
		if (bus.notNil) { bus.free; bus = nil };
	}
}
