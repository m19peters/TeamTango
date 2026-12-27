export const isTraining = (row) => row?.event_kind === 'training'

export const eventKindLabel = (row) => (isTraining(row) ? 'Training' : 'Tournament')
