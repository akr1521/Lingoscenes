import React from 'react';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { render, fireEvent, screen, waitFor } from '@testing-library/react-native';
import { AlphabetExplorer } from '../AlphabetExplorer';
import { foundationsService } from '@/services/foundationsService';
import { useAudioPlayer } from '@/hooks/useAudioPlayer';
import type { AlphabetCharacter } from '@/types/database';

jest.mock('@/services/foundationsService', () => ({
  foundationsService: { getAlphabet: jest.fn() },
}));

jest.mock('@/hooks/useAudioPlayer', () => ({
  useAudioPlayer: jest.fn(),
}));

// The recorder has its own audio/permission logic; it is covered separately.
jest.mock('@/components/PronunciationRecorder', () => {
  const { Text } = jest.requireActual('react-native');
  return {
    PronunciationRecorder: ({ contentId }: { contentId: string }) => <Text>{`recorder:${contentId}`}</Text>,
  };
});

const mockedGetAlphabet = foundationsService.getAlphabet as jest.Mock;
const mockedUseAudioPlayer = useAudioPlayer as jest.Mock;

const makeCharacter = (overrides: Partial<AlphabetCharacter> & { id: string; character: string }): AlphabetCharacter =>
  ({
    language: 'de',
    order_index: 0,
    romanization: null,
    pronunciation_guide: 'guide',
    example_word: null,
    example_translation: null,
    audio_url: null,
    ...overrides,
  }) as AlphabetCharacter;

const CHARACTERS: AlphabetCharacter[] = [
  makeCharacter({
    id: 'c1',
    character: 'ü',
    romanization: 'ue',
    pronunciation_guide: 'Like French "u" with rounded lips',
    example_word: 'über',
    example_translation: 'over',
    audio_url: 'https://cdn.example.com/u.mp3',
  }),
  makeCharacter({ id: 'c2', character: 'ö', pronunciation_guide: 'Like "er" in "fern"', audio_url: null }),
  makeCharacter({ id: 'c3', character: 'ß', pronunciation_guide: 'Sharp s', audio_url: 'https://cdn.example.com/ss.mp3' }),
];

function renderExplorer(language = 'de') {
  const client = new QueryClient({
    defaultOptions: { queries: { retry: false }, mutations: { retry: false } },
  });
  return render(
    <QueryClientProvider client={client}>
      <AlphabetExplorer language={language} />
    </QueryClientProvider>,
  );
}

describe('AlphabetExplorer', () => {
  let audio: { isPlaying: boolean; pause: jest.Mock; replay: jest.Mock };

  beforeEach(() => {
    jest.clearAllMocks();
    audio = { isPlaying: false, pause: jest.fn(), replay: jest.fn() };
    mockedUseAudioPlayer.mockImplementation(() => audio);
  });

  it('shows a loading state while the alphabet is fetching', () => {
    mockedGetAlphabet.mockReturnValue(new Promise(() => {}));
    renderExplorer();
    expect(screen.getByText('Loading alphabet…')).toBeTruthy();
  });

  it('fetches the alphabet for the requested language', async () => {
    mockedGetAlphabet.mockResolvedValue(CHARACTERS);
    renderExplorer('fr');
    await waitFor(() => expect(mockedGetAlphabet).toHaveBeenCalledWith('fr'));
  });

  it('renders the first character with its details and count', async () => {
    mockedGetAlphabet.mockResolvedValue(CHARACTERS);
    renderExplorer();

    expect(await screen.findByText('ü')).toBeTruthy();
    expect(screen.getByText('ue')).toBeTruthy();
    expect(screen.getByText('Like French "u" with rounded lips')).toBeTruthy();
    expect(screen.getByText('über — over')).toBeTruthy();
    expect(screen.getByText('1 / 3')).toBeTruthy();
    expect(screen.getByText('recorder:c1')).toBeTruthy();
  });

  it('omits romanization and example lines when they are null', async () => {
    mockedGetAlphabet.mockResolvedValue([CHARACTERS[1]]);
    renderExplorer();

    expect(await screen.findByText('ö')).toBeTruthy();
    expect(screen.queryByText('ue')).toBeNull();
    expect(screen.getByText('1 / 1')).toBeTruthy();
  });

  it('navigates forward and backward between characters', async () => {
    mockedGetAlphabet.mockResolvedValue(CHARACTERS);
    renderExplorer();
    await screen.findByText('ü');

    fireEvent.press(screen.getByText('Next ›'));
    expect(screen.getByText('ö')).toBeTruthy();
    expect(screen.getByText('2 / 3')).toBeTruthy();

    fireEvent.press(screen.getByText('Next ›'));
    expect(screen.getByText('ß')).toBeTruthy();
    expect(screen.getByText('3 / 3')).toBeTruthy();

    fireEvent.press(screen.getByText('‹ Prev'));
    expect(screen.getByText('ö')).toBeTruthy();
  });

  it('does not navigate past the first or last character', async () => {
    mockedGetAlphabet.mockResolvedValue(CHARACTERS);
    renderExplorer();
    await screen.findByText('ü');

    fireEvent.press(screen.getByText('‹ Prev'));
    expect(screen.getByText('1 / 3')).toBeTruthy();

    fireEvent.press(screen.getByText('Next ›'));
    fireEvent.press(screen.getByText('Next ›'));
    fireEvent.press(screen.getByText('Next ›'));
    expect(screen.getByText('3 / 3')).toBeTruthy();
  });

  it('passes the current character audio URL and a per-character id to the audio hook', async () => {
    mockedGetAlphabet.mockResolvedValue(CHARACTERS);
    renderExplorer();
    await screen.findByText('ü');

    expect(mockedUseAudioPlayer).toHaveBeenLastCalledWith(
      'https://cdn.example.com/u.mp3',
      expect.objectContaining({ id: 'alphabet-c1' }),
    );

    fireEvent.press(screen.getByText('Next ›'));
    expect(mockedUseAudioPlayer).toHaveBeenLastCalledWith(null, expect.objectContaining({ id: 'alphabet-c2' }));
  });

  it('shows the play button only when the character has audio', async () => {
    mockedGetAlphabet.mockResolvedValue(CHARACTERS);
    renderExplorer();
    await screen.findByText('ü');

    expect(screen.getByLabelText('Play pronunciation')).toBeTruthy();

    fireEvent.press(screen.getByText('Next ›'));
    expect(screen.queryByLabelText('Play pronunciation')).toBeNull();
  });

  it('replays audio when idle and pauses when playing', async () => {
    mockedGetAlphabet.mockResolvedValue(CHARACTERS);
    renderExplorer();
    await screen.findByText('ü');

    fireEvent.press(screen.getByLabelText('Play pronunciation'));
    expect(audio.replay).toHaveBeenCalledTimes(1);
    expect(audio.pause).not.toHaveBeenCalled();
  });

  it('pauses instead of replaying while audio is playing', async () => {
    audio.isPlaying = true;
    mockedGetAlphabet.mockResolvedValue(CHARACTERS);
    renderExplorer();
    await screen.findByText('ü');

    fireEvent.press(screen.getByLabelText('Play pronunciation'));
    expect(audio.pause).toHaveBeenCalledTimes(1);
    expect(audio.replay).not.toHaveBeenCalled();
  });

  it('shows the coming-soon message when the language has no characters', async () => {
    mockedGetAlphabet.mockResolvedValue([]);
    renderExplorer('ja');
    expect(await screen.findByText("This language's alphabet guide is coming soon.")).toBeTruthy();
  });

  it('shows an error state when loading fails', async () => {
    mockedGetAlphabet.mockRejectedValue(new Error('network down'));
    renderExplorer();
    expect(await screen.findByText("Couldn't load the alphabet guide.")).toBeTruthy();
  });
});
