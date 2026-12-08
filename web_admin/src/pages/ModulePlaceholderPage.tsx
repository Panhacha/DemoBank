import { CheckCircle2, Layers } from 'lucide-react';
import { useI18n } from '../lib/i18n';

interface ModulePlaceholderPageProps {
  phaseNumber: number;
  titleKm: string;
  titleEn: string;
  descriptionKm: string;
  descriptionEn: string;
  featuresKm: string[];
  featuresEn: string[];
}

export function ModulePlaceholderPage({
  phaseNumber,
  titleKm,
  titleEn,
  descriptionKm,
  descriptionEn,
  featuresKm,
  featuresEn,
}: ModulePlaceholderPageProps) {
  const { isKm, t } = useI18n();
  const features = isKm ? featuresKm : featuresEn;

  return (
    <div className="space-y-6">
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3">
        <div>
          <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg text-xs font-semibold bg-sky-500/15 text-sky-300 border border-sky-500/30 mb-2">
            <Layers className="w-3.5 h-3.5" />
            {t(`ដំណាក់កាលទី ${phaseNumber}`, `Phase ${phaseNumber}`)}
          </span>
          <h1 className="text-2xl font-bold text-white">{t(titleKm, titleEn)}</h1>
          <p className="text-sm text-slate-400 mt-1">{t(descriptionKm, descriptionEn)}</p>
        </div>
      </div>

      <div className="bg-[#0E1628] border border-white/10 rounded-2xl p-6 space-y-4">
        <div className="flex items-center gap-2 text-emerald-300 text-sm font-semibold">
          <CheckCircle2 className="w-4.5 h-4.5" />
          <span>
            {t(
              'Phase 1 រួចរាល់ (Admin Auth Guard & RBAC Active) — មុខងារនេះត្រៀមសាងសង់ក្នុង Phase បន្ទាប់',
              'Phase 1 Foundation Ready — This module is scheduled in the next build phase'
            )}
          </span>
        </div>

        <ul className="grid grid-cols-1 md:grid-cols-2 gap-3 pt-2">
          {features.map((feat, idx) => (
            <li
              key={idx}
              className="px-4 py-3 rounded-xl bg-[#070B14] border border-white/5 text-sm text-slate-300 flex items-center gap-2.5"
            >
              <span className="w-2 h-2 rounded-full bg-sky-400 shrink-0" />
              <span>{feat}</span>
            </li>
          ))}
        </ul>
      </div>
    </div>
  );
}

